//go:build windows

package host

import (
	"errors"
	"io"
	"orbis-desktop/internal/winlocal"
	"os"
)

type windowsTeamStore struct{ path string }

func newTeamStore(path string) teamStore { return windowsTeamStore{path: path} }
func (s windowsTeamStore) Load() (string, error) {
	f, e := os.Open(s.path)
	if e != nil {
		return "", e
	}
	defer f.Close()
	b, e := io.ReadAll(io.LimitReader(f, 65537))
	if e != nil {
		return "", e
	}
	if len(b) > 65536 {
		return "", errors.New("Convite protegido inválido.")
	}
	plain, e := winlocal.UnprotectLocal(b)
	if e != nil {
		return "", e
	}
	return string(plain), nil
}
func (s windowsTeamStore) Save(code string) error {
	return winlocal.SaveProtectedLocal(s.path, []byte(code))
}
func (s windowsTeamStore) Clear() error {
	e := os.Remove(s.path)
	if os.IsNotExist(e) {
		return nil
	}
	return e
}
