//go:build windows

package host

import (
	"errors"
	"runtime"
	"syscall"
	"unsafe"
)

type browseInfo struct {
	Owner       uintptr
	Root        uintptr
	DisplayName *uint16
	Title       *uint16
	Flags       uint32
	Callback    uintptr
	Param       uintptr
	Image       int32
}

func selectLocalFolder() (string, bool, error) {
	// A user invoked this dialog from the loopback workspace. STA COM is required
	// by the modern folder browser; no Explorer/Drive paths are enumerated ahead
	// of time or selected without the user's explicit choice.
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	ole := syscall.NewLazyDLL("ole32.dll")
	shell := syscall.NewLazyDLL("shell32.dll")
	init := ole.NewProc("CoInitializeEx")
	uninit := ole.NewProc("CoUninitialize")
	free := ole.NewProc("CoTaskMemFree")
	browse := shell.NewProc("SHBrowseForFolderW")
	path := shell.NewProc("SHGetPathFromIDListEx")
	hr, _, _ := init.Call(0, 2)
	if int32(hr) < 0 {
		return "", false, errors.New("Seletor de pasta indisponível. Cole o caminho manualmente.")
	}
	defer uninit.Call()
	title, _ := syscall.UTF16PtrFromString("Escolha uma pasta existente para salvar seu backup do Orbis")
	name := make([]uint16, 260)
	bi := browseInfo{Title: title, DisplayName: &name[0], Flags: 0x1 | 0x40 | 0x10}
	pidl, _, _ := browse.Call(uintptr(unsafe.Pointer(&bi)))
	runtime.KeepAlive(title)
	runtime.KeepAlive(name)
	if pidl == 0 {
		return "", true, nil
	}
	defer free.Call(pidl)
	dst := make([]uint16, 32768)
	ok, _, _ := path.Call(pidl, uintptr(unsafe.Pointer(&dst[0])), uintptr(len(dst)), 0)
	if ok == 0 {
		return "", false, errors.New("Escolha uma pasta real no Explorador ou cole seu caminho.")
	}
	return syscall.UTF16ToString(dst), false, nil
}
