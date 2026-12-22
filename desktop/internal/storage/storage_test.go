package storage

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const sid = "0123456789abcdef0123456789abcdef"
const fid = "1234567890abcdef1234567890abcdef"

var host1 = strings.Repeat("a", 64)
var host2 = strings.Repeat("b", 64)

func makeDir(t *testing.T, path string) string {
	t.Helper()
	if e := os.MkdirAll(path, 0700); e != nil {
		t.Fatal(e)
	}
	return path
}
func write(t *testing.T, path string, b []byte) {
	t.Helper()
	if e := os.WriteFile(path, b, 0600); e != nil {
		t.Fatal(e)
	}
}
func fixture(t *testing.T) (profile, source, selected string, raw, original []byte, lease *Lease) {
	t.Helper()
	root := t.TempDir()
	profile = makeDir(t, filepath.Join(root, "profile"))
	var e error
	source, e = Load(profile, host1)
	if e != nil {
		t.Fatal(e)
	}
	makeDir(t, filepath.Join(source, "blobs"))
	lease, e = Acquire(source, host1)
	if e != nil {
		t.Fatal(e)
	}
	t.Cleanup(func() { lease.Close() })
	selected = makeDir(t, filepath.Join(root, "NAS private"))
	original = []byte{0, 77, 255, 31, 10, 1, 99, 0}
	write(t, filepath.Join(source, "blobs", fid+".blob"), original)
	db := map[string]any{
		"schema": 1, "quotaBytes": 102400, "warningBytes": 128,
		"defaultSpaceId": sid, "spaces": []any{map[string]any{"id": sid, "name": "Equipe", "kind": "shared"}},
		"states": map[string]any{
			sid: map[string]any{
				"revision": 5, "space": map[string]any{"id": sid, "name": "Equipe", "kind": "shared"},
				"files": []any{map[string]any{"id": fid, "bytes": len(original), "sha256": digest(original), "filename": "arquivo.dat", "deletedAt": "2026-01-01T00:00:00Z"}},
				"tasks": []any{map[string]any{"id": fid, "title": "Atribuição", "assigneeId": "member-7"}},
			},
		},
		"uploads":     []any{map[string]any{"status": "done", "fileId": fid}},
		"tokens":      []any{map[string]any{"role": "member", "hash": "MEMBER_HASH"}},
		"teamMembers": []any{map[string]any{"id": "member-7", "name": "Equipe", "role": "member"}},
		"jobs":        []any{map[string]any{"status": "done", "id": fid}},
	}
	raw, e = json.Marshal(db)
	if e != nil {
		t.Fatal(e)
	}
	write(t, filepath.Join(source, "index.json"), raw)
	if e = lease.Check(); e != nil {
		t.Fatal(e)
	}
	// Local configuration and identity are outside data and must not be migrated.
	write(t, filepath.Join(profile, "config.php"), []byte("OWNER_SECRET"))
	return
}

func TestFreshProfileAndLease(t *testing.T) {
	profile := filepath.Join(t.TempDir(), "profile")
	path, e := Load(profile, host1)
	if e != nil || !strings.HasSuffix(path, "data") {
		t.Fatalf("load: %s %v", path, e)
	}
	lease, e := Acquire(path, host1)
	if e != nil {
		t.Fatal(e)
	}
	if e = lease.Check(); e != nil {
		t.Fatal(e)
	}
	if second, e := Acquire(path, host1); e == nil {
		second.Close()
		t.Fatal("two simultaneous hosts")
	}
	if e = lease.Close(); e != nil {
		t.Fatal(e)
	}
	if second, e := Acquire(path, host2); e == nil {
		second.Close()
		t.Fatal("another host bound itself to data")
	}
	lease, e = Acquire(path, host1)
	if e != nil {
		t.Fatal(e)
	}
	defer lease.Close()
	write(t, filepath.Join(path, "index.json"), []byte("{}"))
	if e = lease.Check(); e != nil {
		t.Fatal(e)
	}
	if e = os.Remove(filepath.Join(path, "index.json")); e != nil {
		t.Fatal(e)
	}
	if e = lease.Check(); e == nil {
		t.Fatal("catalog deletion silently accepted")
	}
}

func TestMigrateExactDataAndReconnect(t *testing.T) {
	profile, source, selected, raw, original, sourceLease := fixture(t)
	res, e := Select(profile, source, selected, host1)
	if e != nil {
		t.Fatal(e)
	}
	if res.Files != 1 || res.Bytes != int64(len(raw)+len(original)) || !containsDir(res.Path, selected) || res.PreviousPath != source {
		t.Fatalf("bad result %+v", res)
	}
	for _, dir := range []string{source, res.Path} {
		got, e := os.ReadFile(filepath.Join(dir, "index.json"))
		if e != nil || !bytes.Equal(raw, got) {
			t.Fatalf("catalog changed in %s: %v", dir, e)
		}
		got, e = os.ReadFile(filepath.Join(dir, "blobs", fid+".blob"))
		if e != nil || !bytes.Equal(original, got) {
			t.Fatal("original bytes changed")
		}
	}
	if _, e = os.Stat(filepath.Join(res.Path, "config.php")); !os.IsNotExist(e) {
		t.Fatal("local identity/config migrated")
	}
	active, e := Load(profile, host1)
	if e != nil || active != res.Path {
		t.Fatal("selection not persisted", active, e)
	}
	if _, e = Load(profile, host2); e == nil {
		t.Fatal("foreign owner loaded config")
	}
	if e = sourceLease.Close(); e != nil {
		t.Fatal(e)
	}
	remoteLease, e := Acquire(active, host1)
	if e != nil {
		t.Fatal(e)
	}
	if e = remoteLease.Check(); e != nil {
		t.Fatal(e)
	}
	if l, e := Acquire(active, host1); e == nil {
		l.Close()
		t.Fatal("copied identity acquired simultaneous lease")
	}
	if e = remoteLease.Close(); e != nil {
		t.Fatal(e)
	}
	if l, e := Acquire(active, host2); e == nil {
		l.Close()
		t.Fatal("another identity acquired remote marker")
	}
	// Simulate disconnect. The still-existing source must never be chosen as fallback.
	offline := active + "-offline"
	if e = os.Rename(active, offline); e != nil {
		t.Fatal(e)
	}
	if _, e = Load(profile, host1); e == nil {
		t.Fatal("disconnected path silently fell back")
	}
	makeDir(t, active)
	if _, e = Load(profile, host1); e == nil {
		t.Fatal("accepted empty reassigned share")
	}
	if e = os.Remove(active); e != nil {
		t.Fatal(e)
	}
	if e = os.Rename(offline, active); e != nil {
		t.Fatal(e)
	}
	restored, e := Load(profile, host1)
	if e != nil || restored != active {
		t.Fatal("reconnected storage not recovered", e)
	}
	remoteLease, e = Acquire(active, host1)
	if e != nil {
		t.Fatal(e)
	}
	defer remoteLease.Close()
	// Second deliberate migration changes the selection, preserving both prior copies.
	selected2 := makeDir(t, filepath.Join(filepath.Dir(profile), "new NAS"))
	res2, e := Select(profile, active, selected2, host1)
	if e != nil {
		t.Fatal(e)
	}
	if current, e := Load(profile, host1); e != nil || current != res2.Path {
		t.Fatal("second selection not committed", e)
	}
	for _, dir := range []string{source, active, res2.Path} {
		if got, e := os.ReadFile(filepath.Join(dir, "index.json")); e != nil || !bytes.Equal(got, raw) {
			t.Fatal("historic copy missing")
		}
	}
}

func TestRejectIncompleteAndInvalidMigration(t *testing.T) {
	profile, source, selected, raw, _, lease := fixture(t)
	_ = lease
	busy := bytes.Replace(raw, []byte(`"status":"done"`), []byte(`"status":"assembling"`), -1)
	write(t, filepath.Join(source, "index.json"), busy)
	if _, e := Select(profile, source, selected, host1); e == nil || !strings.Contains(e.Error(), "transferências") {
		t.Fatalf("incomplete upload accepted: %v", e)
	}
	write(t, filepath.Join(source, "index.json"), raw)
	path := filepath.Join(source, "blobs", fid+".blob")
	write(t, path, []byte{9, 9, 9, 9, 9, 9, 9, 9})
	if _, e := Select(profile, source, selected, host1); e == nil {
		t.Fatal("bad original accepted")
	}
	entries, e := os.ReadDir(selected)
	if e != nil || len(entries) != 0 {
		t.Fatal("partial copy leaked")
	}
	if current, e := Load(profile, host1); e != nil || current != source {
		t.Fatal("selection changed after failed migration")
	}
	bad := bytes.ReplaceAll(raw, []byte(fid), []byte("../outside"))
	write(t, filepath.Join(source, "index.json"), bad)
	if _, e := Select(profile, source, selected, host1); e == nil {
		t.Fatal("accepted traversal in catalog")
	}
	entries, e = os.ReadDir(selected)
	if e != nil || len(entries) != 0 {
		t.Fatal("partial copy leaked")
	}
}

func TestRejectNonemptyAndProfileAliases(t *testing.T) {
	profile, source, selected, _, _, _ := fixture(t)
	write(t, filepath.Join(selected, "user.txt"), []byte("leave me"))
	if _, e := Select(profile, source, selected, host1); e == nil {
		t.Fatal("accepted nonempty destination")
	}
	if got, e := os.ReadFile(filepath.Join(selected, "user.txt")); e != nil || string(got) != "leave me" {
		t.Fatal("modified user file")
	}
	child := makeDir(t, filepath.Join(profile, "do-not-store"))
	if _, e := Select(profile, source, child, host1); e == nil {
		t.Fatal("selected profile child")
	}
	child = makeDir(t, filepath.Join(source, "do-not-store"))
	if _, e := Select(profile, source, child, host1); e == nil {
		t.Fatal("selected active data child")
	}
	alias := filepath.Join(filepath.Dir(profile), "alias")
	if e := os.Symlink(child, alias); e == nil {
		if _, e := Select(profile, source, alias, host1); e == nil {
			t.Fatal("selected symlink into source")
		}
	}
}

func TestLeaseRejectsChangedMarker(t *testing.T) {
	profile, source, _, _, _, lease := fixture(t)
	b, e := readBinding(source)
	if e != nil {
		t.Fatal(e)
	}
	b.StorageID = strings.Repeat("f", 32)
	newMarker, e := json.Marshal(b)
	if e != nil {
		t.Fatal(e)
	}
	write(t, filepath.Join(source, ownerFile), newMarker)
	if e = lease.Check(); e == nil {
		t.Fatal("changed storage identity ignored")
	}
	// Local defaults have no selection pointer; lease itself prevents accepting
	// the replacement while the current host is running.
	if _, e = os.Stat(filepath.Join(profile, locationFile)); !os.IsNotExist(e) {
		t.Fatal("unexpected selection")
	}
}
