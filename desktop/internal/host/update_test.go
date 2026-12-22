package host

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"os"
	"path/filepath"
	"testing"
)

func TestEmbeddedAndroidUpdate(t *testing.T) {
	src, dst := t.TempDir(), t.TempDir()
	release := filepath.Join(src, "releases")
	if e := os.Mkdir(release, 0700); e != nil {
		t.Fatal(e)
	}
	write := func(dir string, v int, b []byte) androidUpdate {
		m := androidUpdate{VersionName: "1.1.0", VersionCode: v, Bytes: len(b)}
		h := sha256.Sum256(b)
		m.SHA256 = hex.EncodeToString(h[:])
		j, _ := json.Marshal(m)
		if e := os.WriteFile(filepath.Join(dir, "update.apk"), b, 0600); e != nil {
			t.Fatal(e)
		}
		if e := os.WriteFile(filepath.Join(dir, "update.json"), j, 0600); e != nil {
			t.Fatal(e)
		}
		return m
	}
	m := write(release, 10100, []byte("signed apk fixture"))
	if e := prepareAndroidUpdate(src, dst); e != nil {
		t.Fatal(e)
	}
	if _, e := verifiedAPK(filepath.Join(dst, "update.apk"), m); e != nil {
		t.Fatal(e)
	}
	// Retain an existing newer release.
	newer := write(dst, 10200, []byte("newer apk fixture"))
	if e := prepareAndroidUpdate(src, dst); e != nil {
		t.Fatal(e)
	}
	if _, e := verifiedAPK(filepath.Join(dst, "update.apk"), newer); e != nil {
		t.Fatal(e)
	}
	if e := os.WriteFile(filepath.Join(release, "update.apk"), []byte("bad"), 0600); e != nil {
		t.Fatal(e)
	}
	if e := prepareAndroidUpdate(src, dst); e == nil {
		t.Fatal("corrupt release accepted")
	}
}
