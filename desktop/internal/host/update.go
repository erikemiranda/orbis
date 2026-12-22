package host

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
)

type androidUpdate struct {
	VersionName string `json:"versionName"`
	VersionCode int    `json:"versionCode"`
	Bytes       int    `json:"bytes"`
	SHA256      string `json:"sha256"`
}

func parseUpdate(path string) (androidUpdate, error) {
	var m androidUpdate
	st, e := os.Lstat(path)
	if e != nil {
		return m, e
	}
	if !st.Mode().IsRegular() || st.Size() > 4096 {
		return m, errors.New("metadados de atualização inválidos")
	}
	data, e := os.ReadFile(path)
	if e != nil {
		return m, e
	}
	e = json.Unmarshal(data, &m)
	if e != nil || m.VersionCode < 1 || m.Bytes < 1 || m.Bytes > 100<<20 || len(m.SHA256) != 64 {
		return m, errors.New("metadados de atualização inválidos")
	}
	return m, nil
}

func verifiedAPK(path string, m androidUpdate) ([]byte, error) {
	st, e := os.Lstat(path)
	if e != nil {
		return nil, e
	}
	if !st.Mode().IsRegular() || st.Size() != int64(m.Bytes) {
		return nil, errors.New("APK inválido")
	}
	b, e := os.ReadFile(path)
	if e != nil {
		return nil, e
	}
	sum := sha256.Sum256(b)
	if len(b) != m.Bytes || hex.EncodeToString(sum[:]) != m.SHA256 {
		return nil, errors.New("hash do APK inválido")
	}
	return b, nil
}

func atomicUpdateFile(path string, b []byte) error {
	if st, e := os.Lstat(path); e == nil && !st.Mode().IsRegular() {
		return errors.New("destino de atualização inválido")
	} else if e != nil && !os.IsNotExist(e) {
		return e
	}
	f, e := os.CreateTemp(filepath.Dir(path), ".update-*")
	if e != nil {
		return e
	}
	defer os.Remove(f.Name())
	if _, e = f.Write(b); e != nil {
		f.Close()
		return e
	}
	if e = f.Sync(); e != nil {
		f.Close()
		return e
	}
	if e = f.Close(); e != nil {
		return e
	}
	return os.Rename(f.Name(), path)
}

// Install a signed, byte-verified build under the storage lease, before PHP
// begins listening. Bundled installers are not part of workspace migrations.
func prepareAndroidUpdate(runtimeDir, dataDir string) error {
	src := filepath.Join(runtimeDir, "releases")
	m, e := parseUpdate(filepath.Join(src, "update.json"))
	// Source fixtures and developer builds may omit release artifacts.
	if os.IsNotExist(e) {
		return nil
	}
	if e != nil {
		return e
	}
	b, e := verifiedAPK(filepath.Join(src, "update.apk"), m)
	if e != nil {
		return e
	}
	destMeta, destAPK := filepath.Join(dataDir, "update.json"), filepath.Join(dataDir, "update.apk")
	if previous, e := parseUpdate(destMeta); e == nil {
		if previous.VersionCode > m.VersionCode {
			return nil
		}
		if previous == m {
			if _, e = verifiedAPK(destAPK, m); e == nil {
				return nil
			}
		}
	} else if !os.IsNotExist(e) {
		// A malformed interrupted installer can be repaired, but never overwrite
		// a symlink, directory or special file.
		st, statErr := os.Lstat(destMeta)
		if statErr != nil || !st.Mode().IsRegular() {
			return e
		}
	}
	if e = atomicUpdateFile(destAPK, b); e != nil {
		return e
	}
	meta, e := json.Marshal(m)
	if e != nil {
		return e
	}
	return atomicUpdateFile(destMeta, meta)
}
