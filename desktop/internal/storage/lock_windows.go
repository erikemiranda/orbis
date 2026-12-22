//go:build windows

package storage

import (
	"errors"
	"syscall"
)

func lockHost(path string) (func() error, error) {
	p, e := syscall.UTF16PtrFromString(path)
	if e != nil {
		return nil, e
	}
	// Share mode zero asks Windows/SMB to exclude all other opens for the
	// lifetime of this handle. The file remains as an inert marker after close.
	const openReparsePoint = 0x00200000
	h, e := syscall.CreateFile(p, syscall.GENERIC_READ|syscall.GENERIC_WRITE, 0, nil, syscall.OPEN_ALWAYS, syscall.FILE_ATTRIBUTE_NORMAL|openReparsePoint, 0)
	if e != nil {
		return nil, e
	}
	var info syscall.ByHandleFileInformation
	e = syscall.GetFileInformationByHandle(h, &info)
	if e != nil || info.FileAttributes&(syscall.FILE_ATTRIBUTE_DIRECTORY|syscall.FILE_ATTRIBUTE_REPARSE_POINT) != 0 {
		syscall.CloseHandle(h)
		return nil, errors.New("Arquivo de bloqueio inválido.")
	}
	return func() error { return syscall.CloseHandle(h) }, nil
}
