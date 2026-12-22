//go:build windows

package winlocal

import (
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"syscall"
	"unsafe"
)

var kernel = syscall.NewLazyDLL("kernel32.dll")
var user = syscall.NewLazyDLL("user32.dll")
var shell = syscall.NewLazyDLL("shell32.dll")
var crypt = syscall.NewLazyDLL("crypt32.dll")
var localFree = kernel.NewProc("LocalFree")
var messageBox = user.NewProc("MessageBoxW")
var shellExecute = shell.NewProc("ShellExecuteW")
var protect = crypt.NewProc("CryptProtectData")
var unprotect = crypt.NewProc("CryptUnprotectData")
var setConsole = kernel.NewProc("SetConsoleMode")
var getConsole = kernel.NewProc("GetConsoleMode")
var getStd = kernel.NewProc("GetStdHandle")
var createMutex = kernel.NewProc("CreateMutexW")
var closeHandle = kernel.NewProc("CloseHandle")

type blob struct {
	Size uint32
	Data *byte
}

func p(s string) *uint16 { u, _ := syscall.UTF16PtrFromString(s); return u }
func AppData() (string, error) {
	d := os.Getenv("LOCALAPPDATA")
	if d == "" || !filepath.IsAbs(d) {
		return "", errors.New("LocalAppData indisponível")
	}
	return filepath.Join(d, "Orbis"), nil
}
func Dialog(title, message string, err bool) {
	flags := uintptr(0x40)
	if err {
		flags = 0x10
	}
	messageBox.Call(0, uintptr(unsafe.Pointer(p(message))), uintptr(unsafe.Pointer(p(title))), flags)
}
func OpenURL(u string) error {
	r, _, _ := shellExecute.Call(0, uintptr(unsafe.Pointer(p("open"))), uintptr(unsafe.Pointer(p(u))), 0, 0, 1)
	if r <= 32 {
		return errors.New("não foi possível abrir o navegador")
	}
	return nil
}
func protectData(data []byte, decrypt bool) ([]byte, error) {
	if len(data) == 0 || len(data) > 65536 {
		return nil, errors.New("dados inválidos")
	}
	input := blob{Size: uint32(len(data)), Data: &data[0]}
	var output blob
	var result uintptr
	if decrypt {
		result, _, _ = unprotect.Call(uintptr(unsafe.Pointer(&input)), 0, 0, 0, 0, 1, uintptr(unsafe.Pointer(&output)))
	} else {
		result, _, _ = protect.Call(uintptr(unsafe.Pointer(&input)), uintptr(unsafe.Pointer(p("Orbis AI bridge"))), 0, 0, 0, 1, uintptr(unsafe.Pointer(&output)))
	}
	runtime.KeepAlive(data)
	if result == 0 || output.Data == nil || output.Size == 0 {
		return nil, errors.New("DPAPI não conseguiu proteger ou ler o código")
	}
	defer localFree.Call(uintptr(unsafe.Pointer(output.Data)))
	if output.Size > 65536 {
		return nil, errors.New("resposta DPAPI inválida")
	}
	return append([]byte(nil), unsafe.Slice(output.Data, int(output.Size))...), nil
}
func TokenPath() (string, error) {
	d, e := AppData()
	if e != nil {
		return "", e
	}
	return filepath.Join(d, "AI", "bridge-code.bin"), nil
}
func SaveToken(token string) error {
	path, e := TokenPath()
	if e != nil {
		return e
	}
	b, e := protectData([]byte(token), false)
	if e != nil {
		return e
	}
	if e = os.MkdirAll(filepath.Dir(path), 0700); e != nil {
		return e
	}
	tmp, e := os.CreateTemp(filepath.Dir(path), "bridge-*.tmp")
	if e != nil {
		return e
	}
	defer os.Remove(tmp.Name())
	if _, e = tmp.Write(b); e != nil {
		tmp.Close()
		return e
	}
	if e = tmp.Close(); e != nil {
		return e
	}
	// Windows os.Rename cannot replace existing destination; use MoveFileExW with replace.
	move := kernel.NewProc("MoveFileExW")
	r, _, _ := move.Call(uintptr(unsafe.Pointer(p(tmp.Name()))), uintptr(unsafe.Pointer(p(path))), 1|8)
	if r == 0 {
		return errors.New("não foi possível salvar o código protegido")
	}
	return nil
}
func LoadToken() (string, error) {
	path, e := TokenPath()
	if e != nil {
		return "", e
	}
	info, e := os.Stat(path)
	if e != nil {
		return "", e
	}
	if info.Size() <= 0 || info.Size() > 65536 {
		return "", errors.New("arquivo inválido")
	}
	b, e := os.ReadFile(path)
	if e != nil {
		return "", e
	}
	plain, e := protectData(b, true)
	if e != nil {
		return "", e
	}
	return string(plain), nil
}
func ForgetToken() error {
	path, e := TokenPath()
	if e != nil {
		return e
	}
	e = os.Remove(path)
	if os.IsNotExist(e) {
		return nil
	}
	return e
}
func HideInput() (func(), error) {
	// STD_INPUT_HANDLE = -10, ENABLE_ECHO_INPUT = 4.
	h, _, _ := getStd.Call(uintptr(^uint32(9)))
	var mode uint32
	r, _, _ := getConsole.Call(h, uintptr(unsafe.Pointer(&mode)))
	if r == 0 {
		return nil, errors.New("abra o aplicativo em um terminal do Windows")
	}
	r, _, _ = setConsole.Call(h, uintptr(mode&^4))
	if r == 0 {
		return nil, errors.New("não foi possível ocultar a entrada")
	}
	return func() { setConsole.Call(h, uintptr(mode)) }, nil
}
func SingleInstance(name string) (func(), error) {
	h, _, err := createMutex.Call(0, 1, uintptr(unsafe.Pointer(p("Local\\Orbis-"+name))))
	if h == 0 {
		return nil, errors.New("não foi possível iniciar")
	}
	if errno, ok := err.(syscall.Errno); ok && errno == 183 {
		closeHandle.Call(h)
		return nil, errors.New("a ponte já está aberta nesta sessão")
	}
	return func() { closeHandle.Call(h) }, nil
}

// SaveProtectedLocal stores an additional per-user secret with Windows DPAPI.
// The destination must be in the application's private profile and is never
// included in workspace backup archives. Replace is atomic on Windows.
func SaveProtectedLocal(path string, data []byte) error {
	b, e := protectData(data, false)
	if e != nil {
		return e
	}
	if e = os.MkdirAll(filepath.Dir(path), 0700); e != nil {
		return e
	}
	tmp, e := os.CreateTemp(filepath.Dir(path), "credential-*.tmp")
	if e != nil {
		return e
	}
	defer os.Remove(tmp.Name())
	if _, e = tmp.Write(b); e != nil {
		tmp.Close()
		return e
	}
	if e = tmp.Close(); e != nil {
		return e
	}
	move := kernel.NewProc("MoveFileExW")
	r, _, _ := move.Call(uintptr(unsafe.Pointer(p(tmp.Name()))), uintptr(unsafe.Pointer(p(path))), 1|8)
	if r == 0 {
		return errors.New("não foi possível salvar a credencial protegida")
	}
	return nil
}

func UnprotectLocal(data []byte) ([]byte, error) { return protectData(data, true) }
