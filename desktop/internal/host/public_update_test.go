package host

import (
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"net/url"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func fixtureManifest() publicManifest {
	v := "1.1.3"
	file := func(s string) releaseFile {
		n := "Orbis-" + v + s
		return releaseFile{File: n, Bytes: 12, SHA256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa", URL: releasePrefix + v + "/" + n}
	}
	return publicManifest{Schema: 1, VersionName: v, VersionCode: 10103, Android: file(".apk"), Windows: file(".exe")}
}
func TestPublicManifestValidation(t *testing.T) {
	m := fixtureManifest()
	if e := validateManifest(m); e != nil {
		t.Fatal(e)
	}
	for _, mutate := range []func(*publicManifest){
		func(x *publicManifest) { x.Windows.URL = "https://evil.example/Orbis.exe" },
		func(x *publicManifest) { x.Windows.File = "../Orbis.exe" },
		func(x *publicManifest) { x.Windows.Bytes = maxWindowsRelease + 1 },
		func(x *publicManifest) { x.VersionCode = 999 },
		func(x *publicManifest) { x.Android.SHA256 = "invalid" },
	} {
		bad := m
		mutate(&bad)
		if validateManifest(bad) == nil {
			t.Fatal("malformed manifest accepted")
		}
	}
	for _, bad := range []string{"http://release-assets.githubusercontent.com/foo", "https://release-assets.githubusercontent.com.evil/foo", "https://user@release-assets.githubusercontent.com/foo", "https://release-assets.githubusercontent.com:444/foo", "https://github.com/erikemiranda/orbis/releases"} {
		u, _ := url.Parse(bad)
		if safeAssetRedirect(u) {
			t.Fatal("redirect accepted", bad)
		}
	}
	u, _ := url.Parse("https://release-assets.githubusercontent.com/foo?signed=token")
	if !safeAssetRedirect(u) {
		t.Fatal("valid release redirect rejected")
	}
}
func TestPublicUpdateAsync(t *testing.T) {
	calls := 0
	c := &releaseChecker{fetch: func() (publicManifest, error) { calls++; return fixtureManifest(), nil }}
	if s := c.status(true, true); s.Status != "checking" {
		t.Fatal(s)
	}
	deadline := time.Now().Add(time.Second)
	for {
		s := c.status(false, true)
		if s.Status == "available" {
			if !s.DownloadAllowed || s.LatestVersionCode != 10103 {
				t.Fatal(s)
			}
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("never completed")
		}
		time.Sleep(time.Millisecond)
	}
	if s := c.status(true, false); s.DownloadAllowed || calls != 1 {
		t.Fatal("joined download or request spam")
	}
	offline := &releaseChecker{fetch: func() (publicManifest, error) { return publicManifest{}, errors.New("offline") }}
	offline.status(true, true)
	deadline = time.Now().Add(time.Second)
	for {
		if s := offline.status(false, true); s.Status == "offline" {
			if s.DownloadAllowed {
				t.Fatal(s)
			}
			break
		}
		if time.Now().After(deadline) {
			t.Fatal("offline hung")
		}
		time.Sleep(time.Millisecond)
	}
}
func TestPublicExecutableVerification(t *testing.T) {
	b := []byte("not a PE")
	h := sha256.Sum256(b)
	if verifyWindowsRelease(b, releaseFile{Bytes: int64(len(b)), SHA256: hex.EncodeToString(h[:])}) == nil {
		t.Fatal("non-exe accepted")
	}
	path := os.Getenv("ORBIS_TEST_WINDOWS_EXE")
	if path == "" {
		return
	}
	b, e := os.ReadFile(path)
	if e != nil {
		t.Fatal(e)
	}
	h = sha256.Sum256(b)
	f := releaseFile{Bytes: int64(len(b)), SHA256: hex.EncodeToString(h[:])}
	if e = verifyWindowsRelease(b, f); e != nil {
		t.Fatal(e)
	}
	dest := filepath.Join(t.TempDir(), "Orbis.exe")
	if e = saveVerifiedWindowsRelease(dest, b, f); e != nil {
		t.Fatal(e)
	}
	if e = saveVerifiedWindowsRelease(dest, b, f); e == nil {
		t.Fatal("overwrite accepted")
	}
	orig, e := os.ReadFile(dest)
	if e != nil || len(orig) != len(b) || sha256.Sum256(orig) != h {
		t.Fatal("saved bytes changed")
	}
	b[len(b)-1] ^= 1
	if verifyWindowsRelease(b, f) == nil {
		t.Fatal("tampered PE accepted")
	}
}
