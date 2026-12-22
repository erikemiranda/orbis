//go:build !windows

package host

import (
	"os"
	"path/filepath"
)

func downloadsFolder() (string, error) {
	home, e := os.UserHomeDir()
	if e != nil {
		return "", e
	}
	return filepath.Join(home, "Downloads"), nil
}
