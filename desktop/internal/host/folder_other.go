//go:build !windows

package host

import "errors"

func selectLocalFolder() (string, bool, error) {
	return "", false, errors.New("Seletor indisponível. Cole o caminho da pasta.")
}
