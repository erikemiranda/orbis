//go:build windows

package main

import (
	"crypto/sha256"
	"crypto/subtle"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

var flavor = "orbis"
var manifestSHA = ""

const apiVersion = "1.1.2"
const ownerURL = "http://127.0.0.1:39370/"

var user32 = syscall.NewLazyDLL("user32.dll")

func showError(msg string) {
	title := "Orbis"
	if flavor == "mirandesk" {
		title = "Mirandesk"
	}
	t, _ := syscall.UTF16PtrFromString(title)
	m, _ := syscall.UTF16PtrFromString(msg)
	user32.NewProc("MessageBoxW").Call(0, uintptr(unsafe.Pointer(m)), uintptr(unsafe.Pointer(t)), 0x10)
}

type bootInfo struct {
	Version     string `json:"version"`
	NativeHost  bool   `json:"nativeHost"`
	Token       string `json:"token"`
	Fingerprint string `json:"fingerprint"`
	TeamURL     string `json:"teamUrl"`
}
type identity struct {
	Token string
	Cert  []byte
}

func fixedClient() *http.Client {
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.Proxy = nil
	return &http.Client{Transport: tr, Timeout: 2 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
}
func trustedBootstrap(profile string) (bootInfo, error) {
	var b bootInfo
	raw, e := os.ReadFile(filepath.Join(profile, "identity.json"))
	if e != nil {
		return b, e
	}
	var id identity
	if json.Unmarshal(raw, &id) != nil || len(id.Token) < 32 || len(id.Cert) == 0 {
		return b, errors.New("identidade local inválida")
	}
	c := fixedClient()
	defer c.CloseIdleConnections()
	req, e := http.NewRequest("GET", ownerURL+"orbis/local", nil)
	if e != nil {
		return b, e
	}
	req.Header.Set("X-Orbis-Local", "1")
	r, e := c.Do(req)
	if e != nil {
		return b, e
	}
	defer r.Body.Close()
	if r.StatusCode != 200 || json.NewDecoder(io.LimitReader(r.Body, 65536)).Decode(&b) != nil {
		return b, errors.New("resposta do serviço inválida")
	}
	hash := sha256.Sum256(id.Cert)
	if subtle.ConstantTimeCompare([]byte(b.Token), []byte(id.Token)) != 1 || subtle.ConstantTimeCompare([]byte(b.Fingerprint), []byte(hex.EncodeToString(hash[:]))) != 1 {
		return bootInfo{}, errors.New("identidade do serviço não confere")
	}
	if b.Version != apiVersion || !b.NativeHost {
		return bootInfo{}, errors.New("servidor de versão ou modo diferente; encerre o servidor anterior")
	}
	if b.TeamURL != "" {
		u, e := url.Parse(b.TeamURL)
		if e != nil || u.Scheme != "http" || u.Hostname() != "127.0.0.1" || u.Port() == "" || u.User != nil || u.Path != "/" || u.RawQuery != "" || u.Fragment != "" {
			return bootInfo{}, errors.New("origem da equipe inválida")
		}
	}
	return b, nil
}
func ensureHost(root, profile string) error {
	if _, e := trustedBootstrap(profile); e == nil {
		return nil
	}
	cmd := exec.Command(filepath.Join(root, "OrbisHost.exe"), "--headless")
	cmd.Dir = root
	// The service stays independent after this window closes.
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true, CreationFlags: 0x00000200}
	if e := cmd.Start(); e != nil {
		return errors.New("não foi possível iniciar o servidor local")
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	deadline := time.Now().Add(25 * time.Second)
	for time.Now().Before(deadline) {
		if _, e := trustedBootstrap(profile); e == nil {
			return nil
		}
		select {
		case e := <-done:
			// A short-lived companion can simply report an existing host.
			if e == nil {
				if _, e = trustedBootstrap(profile); e == nil {
					return nil
				}
			}
			if ex, ok := e.(*exec.ExitError); ok && ex.ExitCode() == 3 {
				return errors.New("Outra versão do Orbis está ativa. Salve e encerre-a antes de abrir esta versão.")
			}
			if ex, ok := e.(*exec.ExitError); ok && ex.ExitCode() == 5 {
				return errors.New("O servidor está iniciando em outra janela. Aguarde e tente de novo.")
			}
			return errors.New("O servidor local não iniciou. Verifique o Microsoft Visual C++ Redistributable x64, o acesso ao armazenamento e a versão do serviço.")
		case <-time.After(200 * time.Millisecond):
		}
	}
	return errors.New("O servidor local ainda não está disponível. Aguarde e abra novamente.")
}
func verifyPackage(root string) error {
	raw, e := os.ReadFile(filepath.Join(root, "package-manifest.json"))
	if e != nil {
		return errors.New("manifesto ausente; extraia todo o pacote")
	}
	sum := sha256.Sum256(raw)
	if manifestSHA == "" || hex.EncodeToString(sum[:]) != manifestSHA {
		return errors.New("manifesto do pacote inválido")
	}
	var m map[string]string
	if json.Unmarshal(raw, &m) != nil || len(m) < 3 || len(m) > 20000 {
		return errors.New("manifesto inválido")
	}
	for _, n := range []string{"app.rb", "runtime/bin/rubyw.exe", "runtime/wx/lib/wx.rb"} {
		if len(m[n]) != 64 {
			return errors.New("pacote incompleto: " + n)
		}
	}
	if flavor == "orbis" && len(m["OrbisHost.exe"]) != 64 {
		return errors.New("servidor local ausente")
	}
	for n, want := range m {
		rel := filepath.FromSlash(n)
		if n == "" || filepath.IsAbs(rel) || filepath.Clean(rel) != rel || strings.ContainsAny(n, ":\\") || strings.HasPrefix(n, "../") || len(want) != 64 {
			return errors.New("caminho inválido no manifesto")
		}
		p := filepath.Join(root, rel)
		st, e := os.Lstat(p)
		if e != nil || !st.Mode().IsRegular() {
			return errors.New("arquivo ausente ou inválido: " + n)
		}
		f, e := os.Open(p)
		if e != nil {
			return e
		}
		h := sha256.New()
		_, e = io.Copy(h, f)
		f.Close()
		if e != nil || hex.EncodeToString(h.Sum(nil)) != want {
			return errors.New("arquivo do pacote alterado: " + n)
		}
	}
	// Prevent extra unverified code from being picked up by Ruby's load path.
	return filepath.WalkDir(root, func(p string, d os.DirEntry, e error) error {
		if e != nil {
			return e
		}
		rel, e := filepath.Rel(root, p)
		if e != nil {
			return e
		}
		rel = filepath.ToSlash(rel)
		if d.IsDir() {
			return nil
		}
		if rel == "package-manifest.json" || rel == "Orbis.exe" || rel == "Mirandesk.exe" {
			return nil
		}
		// NSIS adds only two installer-owned root files after payload
		// verification. They are never loaded as Ruby/application code.
		if rel == ".ruby-payload-owner" || rel == "Uninstall.exe" {
			name := "Orbis"
			if flavor == "mirandesk" {
				name = "Mirandesk"
			}
			marker := filepath.Join(root, ".ruby-payload-owner")
			st, e := os.Lstat(marker)
			if e != nil || !st.Mode().IsRegular() {
				return errors.New("marcador de instalação inválido")
			}
			b, e := os.ReadFile(marker)
			if e != nil || string(b) != name+".Ruby.Payload.v1" {
				return errors.New("marcador de instalação inválido")
			}
			st, e = os.Lstat(p)
			if e != nil || !st.Mode().IsRegular() {
				return errors.New("arquivo de instalação inválido")
			}
			return nil
		}
		if _, ok := m[rel]; !ok {
			return errors.New("arquivo não previsto no pacote: " + rel)
		}
		return nil
	})
}
func envForRuby(root string) []string {
	var env []string
	for _, v := range os.Environ() {
		key := strings.ToUpper(strings.SplitN(v, "=", 2)[0])
		if key == "PATH" || key == "SSL_CERT_FILE" || key == "SSL_CERT_DIR" || strings.HasPrefix(key, "RUBY") || strings.HasPrefix(key, "GEM_") || strings.HasPrefix(key, "BUNDLE_") || strings.HasPrefix(key, "ORBIS_") || strings.HasPrefix(key, "MIRANDESK_") || strings.HasPrefix(key, "OPENSSL_") {
			continue
		}
		env = append(env, v)
	}
	rt := filepath.Join(root, "runtime")
	bin := filepath.Join(rt, "bin")
	sys := os.Getenv("SystemRoot")
	path := bin
	if filepath.IsAbs(sys) {
		path += ";" + filepath.Join(sys, "System32") + ";" + sys
	}
	gems := filepath.Join(rt, "lib", "ruby", "gems", "4.0.0")
	return append(env, "PATH="+path, "RUBYLIB="+filepath.Join(rt, "wx", "lib"), "GEM_HOME="+gems, "GEM_PATH="+gems, "SSL_CERT_FILE="+filepath.Join(rt, "lib", "ruby", "4.0.0", "etc", "ssl", "cert.pem"), "OPENSSL_MODULES="+filepath.Join(rt, "lib", "ruby", "4.0.0", "lib", "ossl-modules"), "ORBIS_FLAVOR="+flavor, "ORBIS_API_VERSION="+apiVersion, "ORBIS_APP_ROOT="+root)
}
func run() error {
	exe, e := os.Executable()
	if e != nil {
		return e
	}
	root := filepath.Dir(exe)
	if flavor != "orbis" && flavor != "mirandesk" {
		return errors.New("edição inválida")
	}
	if e = verifyPackage(root); e != nil {
		return e
	}
	if flavor == "orbis" {
		local := os.Getenv("LOCALAPPDATA")
		if !filepath.IsAbs(local) {
			return errors.New("perfil Windows indisponível")
		}
		if e = ensureHost(root, filepath.Join(local, "Orbis")); e != nil {
			return e
		}
	}
	cmd := exec.Command(filepath.Join(root, "runtime", "bin", "rubyw.exe"), filepath.Join(root, "app.rb"))
	cmd.Dir = filepath.Join(root, "runtime", "bin")
	cmd.Env = envForRuby(root)
	// rubyw.exe is a GUI executable. SW_HIDE/STARTF_USESHOWWINDOW hides
	// its first ShowWindow call (the main wx Frame) on Windows, while
	// later modal dialogs can still appear. Never hide this GUI process.
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: false}
	brand := "Orbis"
	if flavor == "mirandesk" {
		brand = "Mirandesk"
	}
	logDir := filepath.Join(os.Getenv("LOCALAPPDATA"), brand, "RubyUI")
	if filepath.IsAbs(logDir) && os.MkdirAll(logDir, 0700) == nil {
		if log, err := os.OpenFile(filepath.Join(logDir, "startup.log"), os.O_CREATE|os.O_WRONLY|os.O_TRUNC, 0600); err == nil {
			defer log.Close()
			cmd.Stdout = log
			cmd.Stderr = log
		}
	}
	if e = cmd.Start(); e != nil {
		return fmt.Errorf("Não foi possível abrir o aplicativo Ruby: %w", e)
	}
	// Keep launcher alive as long as its own native UI; no web fallback.
	if e = cmd.Wait(); e != nil {
		return errors.New("A interface Ruby foi encerrada com erro. Confira se o pacote completo foi extraído.")
	}
	return nil
}

// The shell sees the branded launcher and the wx Ruby process as one app.
// Keep these IDs stable across upgrades and distinct across flavors.
func appIdentity() (string, string) {
	if flavor == "orbis" {
		return "Orbis", "ErikeMiranda.Orbis.Ruby"
	}
	if flavor == "mirandesk" {
		return "Mirandesk", "ErikeMiranda.Mirandesk.Ruby"
	}
	return "", ""
}

var shell32 = syscall.NewLazyDLL("shell32.dll")
var ole32 = syscall.NewLazyDLL("ole32.dll")

type winGUID struct {
	D1     uint32
	D2, D3 uint16
	D4     [8]byte
}
type winPropertyKey struct {
	Fmt winGUID
	PID uint32
}

// Native x64 PROPVARIANT has a 16-byte union following its 8-byte header.
type winStringVariant struct {
	VT, Reserved1, Reserved2, Reserved3 uint16
	String                              *uint16
	Padding                             uintptr
}

var pkeyAppID = winPropertyKey{winGUID{0x9f4c2855, 0x9f79, 0x4b39, [8]byte{0xa8, 0xd0, 0xe1, 0xd4, 0x2d, 0xe1, 0xd5, 0xf3}}, 5}
var clsidShellLink = winGUID{0x00021401, 0, 0, [8]byte{0xc0, 0, 0, 0, 0, 0, 0, 0x46}}
var iidShellLinkW = winGUID{0x000214f9, 0, 0, [8]byte{0xc0, 0, 0, 0, 0, 0, 0, 0x46}}
var iidPersistFile = winGUID{0x0000010b, 0, 0, [8]byte{0xc0, 0, 0, 0, 0, 0, 0, 0x46}}
var iidPropertyStore = winGUID{0x886d8eeb, 0x8cf2, 0x4446, [8]byte{0x8d, 0x02, 0xcd, 0xba, 0x1d, 0xbd, 0xcf, 0x99}}
var folderPrograms = winGUID{0xa77f5d77, 0x2e2b, 0x44c3, [8]byte{0xa6, 0xa2, 0xab, 0xa6, 0x01, 0x05, 0x4a, 0x51}}
var folderDesktop = winGUID{0xb4bfcc3a, 0xdb2c, 0x424c, [8]byte{0xb0, 0x29, 0x7f, 0xe9, 0x9a, 0x87, 0xc6, 0x41}}

func failedHRESULT(r uintptr) bool { return int32(r) < 0 }
func comCall(object uintptr, slot uintptr, args ...uintptr) uintptr {
	table := *(*uintptr)(unsafe.Pointer(object))
	method := *(*uintptr)(unsafe.Pointer(table + slot*unsafe.Sizeof(uintptr(0))))
	result, _, _ := syscall.SyscallN(method, append([]uintptr{object}, args...)...)
	return result
}
func comQuery(object uintptr, id *winGUID) (uintptr, error) {
	var out uintptr
	r := comCall(object, 0, uintptr(unsafe.Pointer(id)), uintptr(unsafe.Pointer(&out)))
	runtime.KeepAlive(id)
	if failedHRESULT(r) || out == 0 {
		return 0, fmt.Errorf("COM interface unavailable: 0x%08x", uint32(r))
	}
	return out, nil
}
func knownFolder(id *winGUID) (string, error) {
	var out *uint16
	r, _, _ := shell32.NewProc("SHGetKnownFolderPath").Call(uintptr(unsafe.Pointer(id)), 0, 0, uintptr(unsafe.Pointer(&out)))
	runtime.KeepAlive(id)
	if failedHRESULT(r) || out == nil {
		return "", fmt.Errorf("known folder unavailable: 0x%08x", uint32(r))
	}
	defer ole32.NewProc("CoTaskMemFree").Call(uintptr(unsafe.Pointer(out)))
	var buf []uint16
	for i := 0; i < 32768; i++ {
		v := *(*uint16)(unsafe.Add(unsafe.Pointer(out), i*2))
		if v == 0 {
			return syscall.UTF16ToString(buf), nil
		}
		buf = append(buf, v)
	}
	return "", errors.New("known folder path invalid")
}
func samePath(a, b string) bool { return strings.EqualFold(filepath.Clean(a), filepath.Clean(b)) }

// Called only by setup immediately after creating its own main shortcut. The
// fixed install path, recognized shell folder, name and target are checked;
// never scan/alter the taskbar pin directory or arbitrary user links.
func stampShortcut(path string) error {
	brand, id := appIdentity()
	if brand == "" || !filepath.IsAbs(path) {
		return errors.New("shortcut identity invalid")
	}
	exe, e := os.Executable()
	if e != nil {
		return e
	}
	local := os.Getenv("LOCALAPPDATA")
	if !filepath.IsAbs(local) || !samePath(exe, filepath.Join(local, "Programs", brand+"Ruby", "app", brand+".exe")) {
		return errors.New("shortcut tagging requires installed launcher")
	}
	runtime.LockOSThread()
	defer runtime.UnlockOSThread()
	r, _, _ := ole32.NewProc("CoInitializeEx").Call(0, 2)
	if failedHRESULT(r) {
		return fmt.Errorf("COM initialization failed: 0x%08x", uint32(r))
	}
	defer ole32.NewProc("CoUninitialize").Call()
	allowed := false
	for _, folder := range []*winGUID{&folderPrograms, &folderDesktop} {
		if dir, x := knownFolder(folder); x == nil && samePath(path, filepath.Join(dir, brand+" Ruby.lnk")) {
			allowed = true
		}
	}
	if !allowed {
		return errors.New("shortcut path is not an installer-owned main shortcut")
	}
	return stampMatchingLink(path, exe, id)
}

// COM apartment must already be initialized by the strictly guarded caller.
func stampMatchingLink(path, exe, id string) error {
	st, e := os.Lstat(path)
	if e != nil || !st.Mode().IsRegular() {
		return errors.New("shortcut absent or invalid")
	}
	w, e := syscall.UTF16PtrFromString(path)
	if e != nil {
		return e
	}
	var link uintptr
	r, _, _ := ole32.NewProc("CoCreateInstance").Call(uintptr(unsafe.Pointer(&clsidShellLink)), 0, 1, uintptr(unsafe.Pointer(&iidShellLinkW)), uintptr(unsafe.Pointer(&link)))
	if failedHRESULT(r) || link == 0 {
		return fmt.Errorf("ShellLink unavailable: 0x%08x", uint32(r))
	}
	defer comCall(link, 2)
	persist, e := comQuery(link, &iidPersistFile)
	if e != nil {
		return e
	}
	defer comCall(persist, 2)
	if r = comCall(persist, 5, uintptr(unsafe.Pointer(w)), 2); failedHRESULT(r) {
		return fmt.Errorf("shortcut load failed: 0x%08x", uint32(r))
	}
	target := make([]uint16, 32768)
	r = comCall(link, 3, uintptr(unsafe.Pointer(&target[0])), uintptr(len(target)), 0, 4)
	if failedHRESULT(r) || !samePath(syscall.UTF16ToString(target), exe) {
		return errors.New("shortcut does not point to its branded launcher")
	}
	store, e := comQuery(link, &iidPropertyStore)
	if e != nil {
		return e
	}
	defer comCall(store, 2)
	text, e := syscall.UTF16PtrFromString(id)
	if e != nil {
		return e
	}
	variant := winStringVariant{VT: 31, String: text}
	r = comCall(store, 6, uintptr(unsafe.Pointer(&pkeyAppID)), uintptr(unsafe.Pointer(&variant)))
	runtime.KeepAlive(text)
	runtime.KeepAlive(variant)
	if failedHRESULT(r) {
		return fmt.Errorf("shortcut AppUserModelID failed: 0x%08x", uint32(r))
	}
	if r = comCall(store, 7); failedHRESULT(r) {
		return fmt.Errorf("shortcut property commit failed: 0x%08x", uint32(r))
	}
	if r = comCall(persist, 6, uintptr(unsafe.Pointer(w)), 1); failedHRESULT(r) {
		return fmt.Errorf("shortcut save failed: 0x%08x", uint32(r))
	}
	runtime.KeepAlive(w)
	return nil
}
func main() {
	// This special mode never starts the host or UI and returns status to NSIS.
	if len(os.Args) == 3 && os.Args[1] == "--stamp-shortcut" {
		if stampShortcut(os.Args[2]) != nil {
			os.Exit(2)
		}
		return
	}
	if _, id := appIdentity(); id != "" {
		if w, e := syscall.UTF16PtrFromString(id); e == nil {
			shell32.NewProc("SetCurrentProcessExplicitAppUserModelID").Call(uintptr(unsafe.Pointer(w)))
			runtime.KeepAlive(w)
		}
	}
	if e := run(); e != nil {
		showError(e.Error())
		os.Exit(2)
	}
}
