//go:build windows

package host

import (
	"errors"
	"os"
	"path/filepath"
	"syscall"
	"unsafe"
)

type knownFolderGUID struct {
	D1     uint32
	D2, D3 uint16
	D4     [8]byte
}

func downloadsFolder() (string, error) {
	id := knownFolderGUID{0x374de290, 0x123f, 0x4565, [8]byte{0x91, 0x64, 0x39, 0xc4, 0x92, 0x5e, 0x46, 0x7b}}
	var path *uint16
	shell := syscall.NewLazyDLL("shell32.dll").NewProc("SHGetKnownFolderPath")
	ret, _, _ := shell.Call(uintptr(unsafe.Pointer(&id)), 0, 0, uintptr(unsafe.Pointer(&path)))
	if ret == 0 && path != nil {
		defer syscall.NewLazyDLL("ole32.dll").NewProc("CoTaskMemFree").Call(uintptr(unsafe.Pointer(path)))
		// This is a NUL-terminated Windows-allocated UTF16 path.
		p := (*[32768]uint16)(unsafe.Pointer(path))
		for i := 0; i < len(p); i++ {
			if p[i] == 0 {
				return syscall.UTF16ToString(p[:i]), nil
			}
		}
		return "", errors.New("Pasta Downloads inválida")
	}
	home, e := os.UserHomeDir()
	if e != nil {
		return "", e
	}
	return filepath.Join(home, "Downloads"), nil
}
