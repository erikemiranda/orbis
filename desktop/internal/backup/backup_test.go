package backup

import (
	"archive/zip"
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const sid = "0123456789abcdef0123456789abcdef"
const fid = "1234567890abcdef1234567890abcdef"

func fixture(t *testing.T) (string, string, []byte) {
	t.Helper()
	root := t.TempDir()
	data := filepath.Join(root, "data")
	out := filepath.Join(root, "Drive")
	if err := os.MkdirAll(filepath.Join(data, "blobs"), 0700); err != nil {
		t.Fatal(err)
	}
	if err := os.Mkdir(out, 0700); err != nil {
		t.Fatal(err)
	}
	blob := []byte{0, 7, 255, 56, 10, 100, 42, 0}
	if err := os.WriteFile(filepath.Join(data, "blobs", fid+".blob"), blob, 0600); err != nil {
		t.Fatal(err)
	}
	empty := json.RawMessage("[]")
	sp := map[string]any{"id": sid, "name": "Pessoal", "kind": "personal"}
	state := map[string]any{
		"revision": 2, "space": sp, "notes": []map[string]any{{"id": sid, "title": "Minha nota", "text": "Nota de teste"}},
		"tasks": empty, "events": empty, "messages": empty, "folders": empty,
		"files":  []map[string]any{{"id": fid, "bytes": len(blob), "sha256": digest(blob), "filename": "file.dat", "deletedAt": "2026-01-01T00:00:00Z"}},
		"boards": empty, "boardItems": empty, "aiMessages": empty, "unknownStateCredential": "SECRET_IGNORED_1",
	}
	db := map[string]any{
		"schema": 1, "quotaBytes": 1024, "warningBytes": 128, "spaces": []any{sp}, "states": map[string]any{sid: state},
		"tokens": []any{map[string]string{"hash": "SECRET_TOKEN_HASH"}}, "jobs": []any{map[string]string{"context": "SECRET_JOB_CONTEXT"}},
		"uploads": []any{map[string]string{"filename": "SECRET_PENDING_UPLOAD"}}, "defaultSpaceId": sid, "hostIdentity": "SECRET_IGNORED_2",
	}
	raw, err := json.Marshal(db)
	if err != nil {
		t.Fatal(err)
	}
	if err = os.WriteFile(filepath.Join(data, "index.json"), raw, 0600); err != nil {
		t.Fatal(err)
	}
	if err = os.WriteFile(filepath.Join(data, "identity.json"), []byte("SECRET_HOST_KEY"), 0600); err != nil {
		t.Fatal(err)
	}
	return data, out, raw
}

func readFiles(t *testing.T, path string) map[string][]byte {
	t.Helper()
	r, e := zip.OpenReader(path)
	if e != nil {
		t.Fatal(e)
	}
	defer r.Close()
	items := map[string][]byte{}
	for _, f := range r.File {
		src, e := f.Open()
		if e != nil {
			t.Fatal(e)
		}
		b, e := io.ReadAll(src)
		src.Close()
		if e != nil {
			t.Fatal(e)
		}
		items[f.Name] = b
	}
	return items
}
func writeFiles(t *testing.T, path string, items map[string][]byte) {
	t.Helper()
	out, e := os.Create(path)
	if e != nil {
		t.Fatal(e)
	}
	z := zip.NewWriter(out)
	for name, b := range items {
		w, e := z.Create(name)
		if e != nil {
			t.Fatal(e)
		}
		if _, e = w.Write(b); e != nil {
			t.Fatal(e)
		}
	}
	if e = z.Close(); e != nil {
		t.Fatal(e)
	}
	if e = out.Close(); e != nil {
		t.Fatal(e)
	}
}

func TestCreateAndVerify(t *testing.T) {
	data, out, raw := fixture(t)
	result, e := Create(data, out)
	if e != nil {
		t.Fatal(e)
	}
	if result.Files != 1 || result.Bytes <= 0 || len(result.SHA256) != 64 || !strings.HasPrefix(filepath.Base(result.Path), "Orbis-backup-") {
		t.Fatalf("bad result: %+v", result)
	}
	if e = Verify(result.Path); e != nil {
		t.Fatal(e)
	}
	b, e := os.ReadFile(result.Path)
	if e != nil {
		t.Fatal(e)
	}
	if digest(b) != result.SHA256 || int64(len(b)) != result.Bytes {
		t.Fatal("archive hash/size mismatch")
	}
	items := readFiles(t, result.Path)
	if len(items) != 3 || len(items["blobs/"+fid+".blob"]) != 8 || !strings.Contains(string(items["index.json"]), "Minha nota") {
		t.Fatal("backup lost data")
	}
	for name, body := range items {
		if strings.Contains(string(body), "SECRET_") || strings.Contains(name, "identity") {
			t.Fatalf("secret retained in %s", name)
		}
	}
	var clean map[string]json.RawMessage
	if e = json.Unmarshal(items["index.json"], &clean); e != nil {
		t.Fatal(e)
	}
	for _, k := range []string{"tokens", "jobs", "uploads"} {
		if string(clean[k]) != "[]" {
			t.Fatalf("%s retained", k)
		}
	}
	after, e := os.ReadFile(filepath.Join(data, "index.json"))
	if e != nil || string(after) != string(raw) {
		t.Fatal("source mutated")
	}
	second, e := Create(data, out)
	if e != nil || second.Path == result.Path {
		t.Fatalf("backup overwritten: %v", e)
	}
	entries, e := os.ReadDir(out)
	if e != nil || len(entries) != 2 {
		t.Fatalf("incomplete extra backup: %v", entries)
	}
}
func TestRejectBadOriginalAndDestinations(t *testing.T) {
	data, out, raw := fixture(t)
	if _, e := Create(data, data); e == nil {
		t.Fatal("allowed data destination")
	}
	if _, e := Create(data, "relative"); e == nil {
		t.Fatal("allowed relative path")
	}
	if e := os.WriteFile(filepath.Join(data, "blobs", fid+".blob"), []byte("invalid!"), 0600); e != nil {
		t.Fatal(e)
	}
	if _, e := Create(data, out); e == nil {
		t.Fatal("accepted corrupt original")
	}
	entries, e := os.ReadDir(out)
	if e != nil || len(entries) != 0 {
		t.Fatalf("partial leaked: %v", entries)
	}
	unsafe := strings.Replace(string(raw), fid, "../outside", 1)
	if e = os.WriteFile(filepath.Join(data, "index.json"), []byte(unsafe), 0600); e != nil {
		t.Fatal(e)
	}
	if _, e = Create(data, out); e == nil {
		t.Fatal("accepted traversal")
	}
}
func TestVerifyRejectsTampering(t *testing.T) {
	data, out, _ := fixture(t)
	result, e := Create(data, out)
	if e != nil {
		t.Fatal(e)
	}
	items := readFiles(t, result.Path)
	tampered := filepath.Join(out, "altered.zip")
	items["blobs/"+fid+".blob"] = []byte("changed!")
	writeFiles(t, tampered, items)
	if Verify(tampered) == nil {
		t.Fatal("accepted modified original")
	}
	items = readFiles(t, result.Path)
	items["../outside.txt"] = []byte("bad")
	writeFiles(t, tampered, items)
	if Verify(tampered) == nil {
		t.Fatal("accepted unlisted traversal")
	}
}

func TestExtractVerifiedNewEmptyFolder(t *testing.T) {
	data, out, _ := fixture(t)
	res, e := Create(data, out)
	if e != nil {
		t.Fatal(e)
	}
	dest := filepath.Join(t.TempDir(), "new-data")
	if e = os.Mkdir(dest, 0700); e != nil {
		t.Fatal(e)
	}
	if e = ExtractVerified(res.Path, dest); e != nil {
		t.Fatal(e)
	}
	got, e := os.ReadFile(filepath.Join(dest, "index.json"))
	if e != nil || !strings.Contains(string(got), "Minha nota") {
		t.Fatal("restored catalog missing")
	}
	original, e := os.ReadFile(filepath.Join(dest, "blobs", fid+".blob"))
	if e != nil || digest(original) != digest([]byte{0, 7, 255, 56, 10, 100, 42, 0}) {
		t.Fatal("restored original missing")
	}
	if _, e = os.Stat(filepath.Join(dest, "manifest.json")); !os.IsNotExist(e) {
		t.Fatal("manifest should not be in runtime data")
	}
	if e = ExtractVerified(res.Path, dest); e == nil {
		t.Fatal("overwrote existing restored data")
	}
	after, e := os.ReadFile(filepath.Join(dest, "index.json"))
	if e != nil || string(after) != string(got) {
		t.Fatal("existing contents modified")
	}
}

func TestExtractVerifiedRejectsBadArchive(t *testing.T) {
	data, out, _ := fixture(t)
	res, e := Create(data, out)
	if e != nil {
		t.Fatal(e)
	}
	items := readFiles(t, res.Path)
	items["blobs/"+fid+".blob"] = []byte("changed!")
	bad := filepath.Join(out, "bad.zip")
	writeFiles(t, bad, items)
	dest := filepath.Join(t.TempDir(), "new-data")
	if e = os.Mkdir(dest, 0700); e != nil {
		t.Fatal(e)
	}
	if e = ExtractVerified(bad, dest); e == nil {
		t.Fatal("accepted corrupted backup")
	}
	if list, e := os.ReadDir(dest); e != nil || len(list) != 0 {
		t.Fatal("partial restoration leaked")
	}
	items = readFiles(t, res.Path)
	items["../outside.txt"] = []byte("bad")
	writeFiles(t, bad, items)
	if e = ExtractVerified(bad, dest); e == nil {
		t.Fatal("accepted traversal")
	}
	if list, e := os.ReadDir(dest); e != nil || len(list) != 0 {
		t.Fatal("unsafe extraction")
	}
}

func TestCustomKanbanRoundTrip(t *testing.T) {
	data, out, raw := fixture(t)
	var db map[string]any
	if e := json.Unmarshal(raw, &db); e != nil {
		t.Fatal(e)
	}
	state := db["states"].(map[string]any)[sid].(map[string]any)
	col := "8234567890abcdef1234567890abcdef"
	state["kanbanColumns"] = []any{
		map[string]any{"id": "todo", "title": "A fazer", "kind": "todo"},
		map[string]any{"id": "doing", "title": "Em andamento", "kind": "doing"},
		map[string]any{"id": col, "title": "Revisão de arte", "kind": "doing"},
		map[string]any{"id": "done", "title": "Concluído", "kind": "done"},
	}
	state["tasks"] = []any{map[string]any{"id": fid, "title": "Arte", "status": "doing", "kanbanColumnId": col}}
	raw, e := json.Marshal(db)
	if e != nil {
		t.Fatal(e)
	}
	if e = os.WriteFile(filepath.Join(data, "index.json"), raw, 0600); e != nil {
		t.Fatal(e)
	}
	res, e := Create(data, out)
	if e != nil {
		t.Fatal(e)
	}
	if e = Verify(res.Path); e != nil {
		t.Fatal(e)
	}
	items := readFiles(t, res.Path)
	if strings.Contains(string(items["index.json"]), "SECRET_") {
		t.Fatal("backup leaked secrets")
	}
	dest := filepath.Join(t.TempDir(), "restore")
	if e = os.Mkdir(dest, 0700); e != nil {
		t.Fatal(e)
	}
	if e = ExtractVerified(res.Path, dest); e != nil {
		t.Fatal(e)
	}
	restored, e := os.ReadFile(filepath.Join(dest, "index.json"))
	if e != nil {
		t.Fatal(e)
	}
	var got map[string]any
	if e = json.Unmarshal(restored, &got); e != nil {
		t.Fatal(e)
	}
	s := got["states"].(map[string]any)[sid].(map[string]any)
	columns := s["kanbanColumns"].([]any)
	if len(columns) != 4 || columns[2].(map[string]any)["id"] != col || columns[2].(map[string]any)["title"] != "Revisão de arte" || columns[2].(map[string]any)["kind"] != "doing" {
		t.Fatalf("custom columns lost: %+v", columns)
	}
	if s["tasks"].([]any)[0].(map[string]any)["kanbanColumnId"] != col {
		t.Fatal("task column association lost")
	}
}
func TestRejectMalformedKanban(t *testing.T) {
	data, out, raw := fixture(t)
	var db map[string]any
	if e := json.Unmarshal(raw, &db); e != nil {
		t.Fatal(e)
	}
	state := db["states"].(map[string]any)[sid].(map[string]any)
	for _, bad := range []any{
		nil, []any{},
		[]any{map[string]any{"id": "todo", "title": "T", "kind": "todo"}, map[string]any{"id": "todo", "title": "D", "kind": "doing"}, map[string]any{"id": "done", "title": "C", "kind": "done"}},
		[]any{map[string]any{"id": "todo", "title": "T", "kind": "todo"}, map[string]any{"id": "../escape", "title": "D", "kind": "doing"}, map[string]any{"id": "done", "title": "C", "kind": "done"}},
		[]any{map[string]any{"id": "todo", "title": "T", "kind": "todo", "token": "SECRET_COLUMN"}, map[string]any{"id": "doing", "title": "D", "kind": "doing"}, map[string]any{"id": "done", "title": "C", "kind": "done"}},
		[]any{map[string]any{"id": "todo", "title": "", "kind": "todo"}, map[string]any{"id": "doing", "title": "D", "kind": "doing"}, map[string]any{"id": "done", "title": "C", "kind": "done"}},
		[]any{map[string]any{"id": "todo", "title": "T", "kind": "todo"}, map[string]any{"id": "doing", "title": "D", "kind": "todo"}, map[string]any{"id": "done", "title": "C", "kind": "done"}},
	} {
		state["kanbanColumns"] = bad
		b, e := json.Marshal(db)
		if e != nil {
			t.Fatal(e)
		}
		if e = os.WriteFile(filepath.Join(data, "index.json"), b, 0600); e != nil {
			t.Fatal(e)
		}
		if _, e = Create(data, out); e == nil {
			t.Fatalf("accepted malformed columns: %+v", bad)
		}
		entries, e := os.ReadDir(out)
		if e != nil || len(entries) != 0 {
			t.Fatal("partial archive leaked")
		}
	}
}

func TestRestrictedChatAndProfileRoundTrip(t *testing.T) {
	data, out, raw := fixture(t)
	var db map[string]any
	if e := json.Unmarshal(raw, &db); e != nil {
		t.Fatal(e)
	}
	state := db["states"].(map[string]any)[sid].(map[string]any)
	room := "8234567890abcdef1234567890abcdef"
	member := "9234567890abcdef1234567890abcdef"
	state["chatChannels"] = []any{
		map[string]any{"id": "general", "title": "Geral", "memberIds": []any{}, "restricted": false},
		map[string]any{"id": room, "title": "Sala privada", "memberIds": []any{member}, "restricted": true},
	}
	state["messages"] = []any{map[string]any{"id": fid, "text": "Discussão privada", "channelId": room}}
	state["files"].([]any)[0].(map[string]any)["channelId"] = room
	state["tasks"] = []any{map[string]any{"id": fid, "title": "Trabalho", "startedAt": "2026-01-01T11:22:33Z", "completedAt": "2026-01-01T12:22:33Z"}}
	db["ownerProfile"] = map[string]any{"name": "Nome", "avatar": "leaf", "position": "Gestora", "company": "Estúdio", "credential": "SECRET_OWNER"}
	db["tokens"] = []any{map[string]any{"id": member, "hash": "SECRET_MEMBER_TOKEN"}}
	b, e := json.Marshal(db)
	if e != nil {
		t.Fatal(e)
	}
	if e = os.WriteFile(filepath.Join(data, "index.json"), b, 0600); e != nil {
		t.Fatal(e)
	}
	res, e := Create(data, out)
	if e != nil {
		t.Fatal(e)
	}
	if e = Verify(res.Path); e != nil {
		t.Fatal(e)
	}
	items := readFiles(t, res.Path)
	if strings.Contains(string(items["index.json"]), "SECRET_") {
		t.Fatal("secret leaked")
	}
	dest := filepath.Join(t.TempDir(), "restore")
	if e = os.Mkdir(dest, 0700); e != nil {
		t.Fatal(e)
	}
	if e = ExtractVerified(res.Path, dest); e != nil {
		t.Fatal(e)
	}
	restored, e := os.ReadFile(filepath.Join(dest, "index.json"))
	if e != nil {
		t.Fatal(e)
	}
	var got map[string]any
	if e = json.Unmarshal(restored, &got); e != nil {
		t.Fatal(e)
	}
	s := got["states"].(map[string]any)[sid].(map[string]any)
	rooms := s["chatChannels"].([]any)
	priv := rooms[1].(map[string]any)
	if len(rooms) != 2 || priv["id"] != room || priv["title"] != "Sala privada" || priv["restricted"] != true || priv["memberIds"].([]any)[0] != member {
		t.Fatalf("private room lost: %+v", rooms)
	}
	for _, k := range []string{"messages", "files"} {
		if s[k].([]any)[0].(map[string]any)["channelId"] != room {
			t.Fatalf("%s room association lost", k)
		}
	}
	task := s["tasks"].([]any)[0].(map[string]any)
	if task["startedAt"] != "2026-01-01T11:22:33Z" || task["completedAt"] != "2026-01-01T12:22:33Z" {
		t.Fatal("task timing lost")
	}
	p := got["ownerProfile"].(map[string]any)
	if p["position"] != "Gestora" || p["company"] != "Estúdio" || len(p) != 4 {
		t.Fatalf("owner profile incorrect: %+v", p)
	}
	if len(got["tokens"].([]any)) != 0 {
		t.Fatal("restored credentials")
	}
}

func TestRejectMalformedChats(t *testing.T) {
	data, out, raw := fixture(t)
	var db map[string]any
	if e := json.Unmarshal(raw, &db); e != nil {
		t.Fatal(e)
	}
	state := db["states"].(map[string]any)[sid].(map[string]any)
	room := "8234567890abcdef1234567890abcdef"
	member := "9234567890abcdef1234567890abcdef"
	general := map[string]any{"id": "general", "title": "Geral", "memberIds": []any{}, "restricted": false}
	for _, bad := range []any{
		nil, []any{},
		[]any{map[string]any{"id": room, "title": "Privado", "memberIds": []any{}, "restricted": true}},
		[]any{general, general},
		[]any{general, map[string]any{"id": "../outside", "title": "Privado", "memberIds": []any{}, "restricted": true}},
		[]any{general, map[string]any{"id": room, "title": "Privado", "memberIds": []any{strings.Repeat("a", 64)}, "restricted": true}},
		[]any{general, map[string]any{"id": room, "title": "Privado", "memberIds": []any{member, member}, "restricted": true}},
		[]any{general, map[string]any{"id": room, "title": "Privado", "memberIds": []any{}, "restricted": false}},
		[]any{general, map[string]any{"id": room, "title": "Privado", "memberIds": []any{}, "restricted": true, "token": "SECRET_CHAT"}},
		[]any{general, map[string]any{"id": room, "title": "", "memberIds": []any{}, "restricted": true}},
		[]any{map[string]any{"id": "general", "title": "Geral", "memberIds": []any{member}, "restricted": false}},
		[]any{map[string]any{"id": "general", "title": "Geral", "memberIds": []any{}, "restricted": nil}},
	} {
		state["chatChannels"] = bad
		b, e := json.Marshal(db)
		if e != nil {
			t.Fatal(e)
		}
		if e = os.WriteFile(filepath.Join(data, "index.json"), b, 0600); e != nil {
			t.Fatal(e)
		}
		if _, e = Create(data, out); e == nil {
			t.Fatalf("accepted malformed rooms: %+v", bad)
		}
		entries, e := os.ReadDir(out)
		if e != nil || len(entries) != 0 {
			t.Fatal("partial archive leaked")
		}
	}
	state["chatChannels"] = []any{general}
	state["messages"] = []any{map[string]any{"channelId": room, "text": "orphan"}}
	b, e := json.Marshal(db)
	if e != nil {
		t.Fatal(e)
	}
	if e = os.WriteFile(filepath.Join(data, "index.json"), b, 0600); e != nil {
		t.Fatal(e)
	}
	if _, e = Create(data, out); e == nil {
		t.Fatal("accepted message to unknown room")
	}
}

func TestWorkspaceBrandingRoundTrip(t *testing.T) {
	data, out, raw := fixture(t)
	var db map[string]any
	if e := json.Unmarshal(raw, &db); e != nil {
		t.Fatal(e)
	}
	s := db["states"].(map[string]any)[sid].(map[string]any)
	f := s["files"].([]any)[0].(map[string]any)
	// A tiny PNG original; the portable snapshot must retain its exact bytes.
	logo := []byte{137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 1, 0, 0, 0, 1, 8, 6, 0, 0, 0, 31, 21, 196, 137, 0, 0, 0, 13, 73, 68, 65, 84, 8, 215, 99, 248, 207, 192, 240, 31, 0, 5, 0, 1, 255, 137, 153, 61, 29, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130}
	f["mime"] = "image/png"
	f["channelId"] = "general"
	f["bytes"] = len(logo)
	f["sha256"] = digest(logo)
	delete(f, "deletedAt")
	if e := os.WriteFile(filepath.Join(data, "blobs", fid+".blob"), logo, 0600); e != nil {
		t.Fatal(e)
	}
	s["branding"] = map[string]any{"name": "Estúdio Orbis", "logoFileId": fid}
	b, e := json.Marshal(db)
	if e != nil {
		t.Fatal(e)
	}
	if e = os.WriteFile(filepath.Join(data, "index.json"), b, 0600); e != nil {
		t.Fatal(e)
	}
	res, e := Create(data, out)
	if e != nil {
		t.Fatal(e)
	}
	if e = Verify(res.Path); e != nil {
		t.Fatal(e)
	}
	dest := filepath.Join(t.TempDir(), "restore")
	if e = os.Mkdir(dest, 0700); e != nil {
		t.Fatal(e)
	}
	if e = ExtractVerified(res.Path, dest); e != nil {
		t.Fatal(e)
	}
	got, e := os.ReadFile(filepath.Join(dest, "index.json"))
	if e != nil {
		t.Fatal(e)
	}
	if strings.Contains(string(got), "SECRET_") {
		t.Fatal("backup leaked credentials")
	}
	var d map[string]any
	if e = json.Unmarshal(got, &d); e != nil {
		t.Fatal(e)
	}
	brand := d["states"].(map[string]any)[sid].(map[string]any)["branding"].(map[string]any)
	if brand["name"] != "Estúdio Orbis" || brand["logoFileId"] != fid || len(brand) != 2 {
		t.Fatalf("branding lost: %+v", brand)
	}
	original, e := os.ReadFile(filepath.Join(dest, "blobs", fid+".blob"))
	if e != nil || digest(original) != digest(logo) {
		t.Fatal("logo blob lost")
	}
}

func TestRejectUnsafeWorkspaceBranding(t *testing.T) {
	data, out, raw := fixture(t)
	var db map[string]any
	if e := json.Unmarshal(raw, &db); e != nil {
		t.Fatal(e)
	}
	s := db["states"].(map[string]any)[sid].(map[string]any)
	f := s["files"].([]any)[0].(map[string]any)
	room := "8234567890abcdef1234567890abcdef"
	s["chatChannels"] = []any{
		map[string]any{"id": "general", "title": "Geral", "memberIds": []any{}, "restricted": false},
		map[string]any{"id": room, "title": "Privado", "memberIds": []any{}, "restricted": true},
	}
	f["mime"] = "image/png"
	delete(f, "deletedAt")
	f["channelId"] = room
	s["branding"] = map[string]any{"name": "Estúdio", "logoFileId": fid}
	reject := func() {
		t.Helper()
		b, e := json.Marshal(db)
		if e != nil {
			t.Fatal(e)
		}
		if e = os.WriteFile(filepath.Join(data, "index.json"), b, 0600); e != nil {
			t.Fatal(e)
		}
		if _, e = Create(data, out); e == nil {
			t.Fatalf("accepted unsafe branding: %+v / %+v", s["branding"], f)
		}
		entries, e := os.ReadDir(out)
		if e != nil || len(entries) != 0 {
			t.Fatal("partial archive leaked")
		}
	}
	reject() // private logo
	f["channelId"] = "general"
	f["deletedAt"] = "2026-01-01T00:00:00Z"
	reject()
	delete(f, "deletedAt")
	f["mime"] = "text/html"
	reject()
	f["mime"] = "image/png"
	for _, bad := range []any{
		nil, map[string]any{"name": "Estúdio", "logoFileId": "../outside"},
		map[string]any{"name": "Estúdio", "logoFileId": room},
		map[string]any{"name": "Estúdio", "logoFileId": nil},
		map[string]any{"name": "Estúdio", "logoFileId": "", "token": "SECRET_BRAND"},
		map[string]any{"name": strings.Repeat("a", 161), "logoFileId": ""},
		map[string]any{"name": nil, "logoFileId": ""},
	} {
		s["branding"] = bad
		reject()
	}
}
