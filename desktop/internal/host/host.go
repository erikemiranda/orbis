// Package host runs Orbis entirely on the user's PC, with an authenticated,
// pinned TLS endpoint for phones on a private IPv4 LAN.
package host

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"crypto/tls"
	"crypto/x509"
	"crypto/x509/pkix"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net"
	"net/http"
	"net/http/httputil"
	"net/netip"
	"net/url"
	"orbis-desktop/internal/backup"
	"orbis-desktop/internal/storage"
	"os"
	"os/exec"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"sync"
	"sync/atomic"
	"time"
)

const LocalPort = 39370
const LANPort = 39371
const Version = "1.1.2"

type identity struct {
	Token     string
	Cert, Key []byte
}
type PairingCode struct {
	Address string `json:"address"`
	Code    string `json:"code"`
}
type LocalInfo struct {
	Version      string        `json:"version,omitempty"`
	NativeHost   bool          `json:"nativeHost,omitempty"`
	Token        string        `json:"token"`
	PairingCodes []PairingCode `json:"pairingCodes"`
	Fingerprint  string        `json:"fingerprint,omitempty"`
	Team         bool          `json:"team,omitempty"`
	HostURL      string        `json:"hostUrl,omitempty"`
	TeamURL      string        `json:"teamUrl,omitempty"`
	TeamSaved    bool          `json:"teamSaved,omitempty"`
}
type Instance struct {
	local    *http.Server
	lane     []*http.Server
	php      *exec.Cmd
	phpDone  chan error
	stop     chan struct{}
	Info     LocalInfo
	LocalURL string
	TeamURL  string
	teams    *teamManager
	lease    *storage.Lease
}

func digest(b []byte) string { s := sha256.Sum256(b); return hex.EncodeToString(s[:]) }
func randomToken() (string, error) {
	b := make([]byte, 32)
	_, err := rand.Read(b)
	return base64.RawURLEncoding.EncodeToString(b), err
}
func deriveCertificate(addrs []net.IP) ([]byte, []byte, error) {
	key, e := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	if e != nil {
		return nil, nil, e
	}
	serial, e := rand.Int(rand.Reader, new(big.Int).Lsh(big.NewInt(1), 128))
	if e != nil {
		return nil, nil, e
	}
	now := time.Now()
	tpl := &x509.Certificate{SerialNumber: serial, Subject: pkix.Name{CommonName: "Orbis private workspace"}, NotBefore: now.Add(-24 * time.Hour), NotAfter: now.AddDate(10, 0, 0), KeyUsage: x509.KeyUsageDigitalSignature, ExtKeyUsage: []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth}, BasicConstraintsValid: true, IPAddresses: append([]net.IP{net.ParseIP("127.0.0.1")}, addrs...)}
	der, e := x509.CreateCertificate(rand.Reader, tpl, tpl, &key.PublicKey, key)
	if e != nil {
		return nil, nil, e
	}
	k, e := x509.MarshalPKCS8PrivateKey(key)
	return der, k, e
}
func ensureIdentity(dir string, addrs []net.IP) (identity, error) {
	var id identity
	p := filepath.Join(dir, "identity.json")
	b, e := os.ReadFile(p)
	if e == nil {
		if json.Unmarshal(b, &id) != nil {
			return id, errors.New("identidade local ilegível; restaure seu backup")
		}
		token, e := base64.RawURLEncoding.DecodeString(id.Token)
		if e != nil || len(token) != 32 {
			return id, errors.New("identidade local inválida")
		}
		if _, e := certPair(id); e != nil {
			return id, e
		}
		return id, nil
	}
	if !os.IsNotExist(e) {
		return id, e
	}
	id.Token, e = randomToken()
	if e != nil {
		return id, e
	}
	id.Cert, id.Key, e = deriveCertificate(addrs)
	if e != nil {
		return id, e
	}
	b, e = json.Marshal(id)
	if e != nil {
		return id, e
	}
	// Lock identity creation by O_EXCL; do not silently replace existing keys.
	f, e := os.OpenFile(p, os.O_CREATE|os.O_WRONLY|os.O_EXCL, 0600)
	if e != nil {
		return id, e
	}
	if _, e = f.Write(b); e != nil {
		f.Close()
		os.Remove(p)
		return id, e
	}
	e = f.Sync()
	ce := f.Close()
	if e == nil {
		e = ce
	}
	return id, e
}
func certPair(id identity) (tls.Certificate, error) {
	cert, e := x509.ParseCertificate(id.Cert)
	if e != nil {
		return tls.Certificate{}, e
	}
	key, e := x509.ParsePKCS8PrivateKey(id.Key)
	if e != nil {
		return tls.Certificate{}, e
	}
	ek, ok := key.(*ecdsa.PrivateKey)
	pub, ok2 := cert.PublicKey.(*ecdsa.PublicKey)
	if !ok || !ok2 || !pub.Equal(&ek.PublicKey) {
		return tls.Certificate{}, errors.New("certificado local inválido")
	}
	return tls.Certificate{Certificate: [][]byte{id.Cert}, PrivateKey: key, Leaf: cert}, nil
}
func privateV4(ip net.IP) bool {
	v4 := ip.To4()
	if v4 == nil {
		return false
	}
	return v4[0] == 10 || v4[0] == 172 && v4[1] >= 16 && v4[1] <= 31 || v4[0] == 192 && v4[1] == 168
}
func PrivateAddresses() []net.IP {
	list, _ := net.Interfaces()
	var found []net.IP
	seen := map[string]bool{}
	for _, iface := range list {
		if iface.Flags&net.FlagUp == 0 || iface.Flags&net.FlagLoopback != 0 {
			continue
		}
		addrs, _ := iface.Addrs()
		for _, addr := range addrs {
			ip, _, e := net.ParseCIDR(addr.String())
			if e != nil || !privateV4(ip) || seen[ip.String()] {
				continue
			}
			seen[ip.String()] = true
			found = append(found, ip)
		}
	}
	sort.Slice(found, func(i, j int) bool { return found[i].String() < found[j].String() })
	return found
}

// Extracts only regular, strictly contained payload paths; no user data is stored
// in this versioned runtime tree. Input is an embedded, build-generated zip.
func ExtractPayload(root string, payload []byte) (string, error) {
	if len(payload) < 32 {
		return "", errors.New("pacote de execução ausente; use o build completo")
	}
	hash := digest(payload)
	dest := filepath.Join(root, "runtime", hash[:20])
	// Verify a marker before reusing the versioned runtime. A completed extraction
	// is atomically renamed; failed starts never overwrite the user's data.
	if marker, e := os.ReadFile(filepath.Join(dest, ".complete")); e == nil && string(marker) == hash {
		return dest, nil
	}
	if e := os.MkdirAll(filepath.Dir(dest), 0700); e != nil {
		return "", e
	}
	tmp, e := os.MkdirTemp(filepath.Dir(dest), "extract-")
	if e != nil {
		return "", e
	}
	defer os.RemoveAll(tmp)
	zr, e := zip.NewReader(bytes.NewReader(payload), int64(len(payload)))
	if e != nil {
		return "", e
	}
	total := uint64(0)
	for _, f := range zr.File {
		name := filepath.FromSlash(f.Name)
		clean := filepath.Clean(name)
		if clean == "." || filepath.IsAbs(clean) || strings.HasPrefix(clean, ".."+string(os.PathSeparator)) || clean == ".." || strings.Contains(name, ":") || f.Mode()&os.ModeSymlink != 0 {
			return "", errors.New("arquivo de execução inválido")
		}
		out := filepath.Join(tmp, clean)
		if f.FileInfo().IsDir() {
			if e = os.MkdirAll(out, 0700); e != nil {
				return "", e
			}
			continue
		}
		if !f.Mode().IsRegular() {
			return "", errors.New("tipo de arquivo inválido")
		}
		total += f.UncompressedSize64
		if total > 400<<20 {
			return "", errors.New("pacote excede limite")
		}
		if e = os.MkdirAll(filepath.Dir(out), 0700); e != nil {
			return "", e
		}
		r, e := f.Open()
		if e != nil {
			return "", e
		}
		target, e := os.OpenFile(out, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0700)
		if e != nil {
			r.Close()
			return "", e
		}
		n, e := io.Copy(target, io.LimitReader(r, int64(f.UncompressedSize64)+1))
		r.Close()
		ce := target.Close()
		if e != nil {
			return "", e
		}
		if ce != nil {
			return "", ce
		}
		if uint64(n) != f.UncompressedSize64 {
			return "", errors.New("pacote truncado")
		}
	}
	if e = os.WriteFile(filepath.Join(tmp, ".complete"), []byte(hash), 0600); e != nil {
		return "", e
	}
	if e = os.Rename(tmp, dest); e != nil {
		return "", e
	}
	return dest, nil
}
func validHost(host, expected string) bool { return host == expected }
func validOrigin(r *http.Request, expected string) bool {
	o := r.Header.Get("Origin")
	if o != "" && o != expected {
		return false
	}
	switch r.Header.Get("Sec-Fetch-Site") {
	case "cross-site":
		return false
	case "same-site":
		// A normal document navigation between the two loopback origins may
		// fetch the static index. API, token and control routes remain inaccessible
		// to another loopback port and can only be fetched from their own origin.
		return o == "" && r.Method == http.MethodGet && (r.URL.Path == "/" || r.URL.Path == "/index.html") && r.Header.Get("Sec-Fetch-Mode") == "navigate" && r.Header.Get("Sec-Fetch-Dest") == "document"
	}
	return true
}
func loopbackRemote(r *http.Request) bool {
	h, _, e := net.SplitHostPort(r.RemoteAddr)
	return e == nil && net.ParseIP(h) != nil && net.ParseIP(h).IsLoopback()
}
func onlyPrivateRemote(r *http.Request) bool {
	h, _, e := net.SplitHostPort(r.RemoteAddr)
	return e == nil && privateV4(net.ParseIP(h))
}
func jsonReply(w http.ResponseWriter, v any) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.Header().Set("X-Content-Type-Options", "nosniff")
	_ = json.NewEncoder(w).Encode(v)
}

// All API requests go through this per-host gate. A manual snapshot waits
// briefly for currently active API work, then prevents new writes/read streams
// until the immutable archive has been committed. No changes to live data.
type operations struct {
	gate       sync.RWMutex
	closing    atomic.Bool
	picker     atomic.Bool
	profileDir string
	teams      *teamManager
	dataDir    string
	hostID     string
	lease      *storage.Lease
}

func (o *operations) acquireBackup(ctx context.Context) bool {
	deadline := time.NewTimer(8 * time.Second)
	defer deadline.Stop()
	tick := time.NewTicker(100 * time.Millisecond)
	defer tick.Stop()
	for {
		if o.closing.Load() {
			return false
		}
		if o.gate.TryLock() {
			if o.closing.Load() {
				o.gate.Unlock()
				return false
			}
			return true
		}
		select {
		case <-ctx.Done():
			return false
		case <-deadline.C:
			return false
		case <-tick.C:
		}
	}
}

// WithinProfile returns true for same/descendant folder or an unresolvable folder.
func WithinProfile(folder, profile string) bool {
	resolved, e := filepath.EvalSymlinks(folder)
	if e != nil {
		return true
	}
	base, e := filepath.EvalSymlinks(profile)
	if e != nil {
		return true
	}
	rel, e := filepath.Rel(base, resolved)
	if e != nil {
		return false
	} // e.g. a different Windows volume
	return rel == "." || (rel != ".." && !strings.HasPrefix(rel, ".."+string(os.PathSeparator)))
}
func jsonError(w http.ResponseWriter, status int, message string) {
	w.Header().Set("Content-Type", "application/json; charset=utf-8")
	w.Header().Set("Cache-Control", "no-store")
	w.WriteHeader(status)
	_ = json.NewEncoder(w).Encode(map[string]string{"error": message})
}
func handler(root string, backend *url.URL, expected string, isLocal bool, inf LocalInfo, stop func(), ops *operations) http.Handler {
	scheme := "https"
	if isLocal {
		scheme = "http"
	}
	origin := scheme + "://" + expected
	// Direct PHP traffic is loopback only, with no proxy discovery. Frontend
	// static files are served separately, so an unexpected path cannot execute PHP.
	rp := httputil.NewSingleHostReverseProxy(backend)
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.Proxy = nil
	tr.ResponseHeaderTimeout = 120 * time.Second
	rp.Transport = tr
	oldDirector := rp.Director
	rp.Director = func(r *http.Request) {
		oldDirector(r)
		r.Host = backend.Host
		r.Header.Del("Origin")
		r.Header.Del("Cookie")
		r.Header.Del("X-Orbis-Local")
		r.Header.Del("Forwarded")
		r.Header.Del("X-Forwarded-For")
		r.Header.Del("X-Forwarded-Host")
		r.Header.Del("X-Forwarded-Proto")
	}
	rp.ErrorHandler = func(w http.ResponseWriter, r *http.Request, e error) {
		http.Error(w, "Servidor local indisponível", http.StatusServiceUnavailable)
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !validHost(r.Host, expected) || !validOrigin(r, origin) || (isLocal && !loopbackRemote(r)) || (!isLocal && !onlyPrivateRemote(r)) {
			http.Error(w, "Acesso recusado", http.StatusForbidden)
			return
		}
		w.Header().Set("X-Content-Type-Options", "nosniff")
		w.Header().Set("Referrer-Policy", "no-referrer")
		w.Header().Set("X-Frame-Options", "DENY")
		switch r.URL.Path {
		case "/orbis/update/status":
			if !isLocal {
				http.NotFound(w, r)
				return
			}
			handlePublicStatus(w, r, true)
			return
		case "/orbis/update/download":
			if !isLocal || ops == nil || r.Method != http.MethodPost || r.Header.Get("X-Orbis-Local") != "1" {
				http.NotFound(w, r)
				return
			}
			var body struct {
				Folder  string `json:"folder"`
				Confirm bool   `json:"confirm"`
			}
			r.Body = http.MaxBytesReader(w, r.Body, 8192)
			defer r.Body.Close()
			dec := json.NewDecoder(r.Body)
			dec.DisallowUnknownFields()
			if dec.Decode(&body) != nil || dec.Decode(new(any)) != io.EOF || !body.Confirm {
				jsonError(w, 400, "Confirme o download da atualização.")
				return
			}
			result, e := publicUpdates.download(r.Context(), body.Folder, ops.profileDir, ops.dataDir)
			if e != nil {
				jsonError(w, 400, e.Error())
				return
			}
			jsonReply(w, result)
			return
		case "/orbis/local":
			if !isLocal || r.Method != http.MethodGet || r.Header.Get("X-Orbis-Local") != "1" {
				http.NotFound(w, r)
				return
			}
			localInfo := inf
			if ops != nil && ops.teams != nil {
				localInfo.TeamURL, localInfo.TeamSaved = ops.teams.state()
			}
			jsonReply(w, localInfo)
			return
		case "/orbis/team/join":
			if !isLocal || r.Method != http.MethodPost || r.Header.Get("X-Orbis-Local") != "1" || ops == nil || ops.teams == nil {
				http.NotFound(w, r)
				return
			}
			if ops.closing.Load() {
				jsonError(w, 409, "O Orbis está encerrando.")
				return
			}
			var body struct {
				Code string `json:"code"`
			}
			r.Body = http.MaxBytesReader(w, r.Body, 2048)
			defer r.Body.Close()
			dec := json.NewDecoder(r.Body)
			dec.DisallowUnknownFields()
			if dec.Decode(&body) != nil || dec.Decode(new(any)) != io.EOF {
				jsonError(w, 400, "Convite inválido.")
				return
			}
			u, saved, e := ops.teams.join(r.Context(), body.Code)
			if e != nil {
				jsonError(w, 400, e.Error())
				return
			}
			jsonReply(w, map[string]any{"url": u, "saved": saved})
			return
		case "/orbis/team/leave":
			if !isLocal || r.Method != http.MethodPost || r.Header.Get("X-Orbis-Local") != "1" || ops == nil || ops.teams == nil {
				http.NotFound(w, r)
				return
			}
			if e := ops.teams.leave(); e != nil {
				jsonError(w, 400, e.Error())
				return
			}
			jsonReply(w, map[string]bool{"ok": true})
			return
		case "/orbis/backup/select", "/orbis/storage/select":
			if !isLocal || r.Method != http.MethodPost || r.Header.Get("X-Orbis-Local") != "1" || ops == nil {
				http.NotFound(w, r)
				return
			}
			if !ops.picker.CompareAndSwap(false, true) {
				jsonError(w, 409, "Um seletor de pasta já está aberto.")
				return
			}
			defer ops.picker.Store(false)
			folder, cancelled, e := selectLocalFolder()
			if e != nil {
				jsonError(w, 501, e.Error())
				return
			}
			if cancelled {
				jsonReply(w, map[string]bool{"cancelled": true})
				return
			}
			jsonReply(w, map[string]string{"folder": folder})
			return
		case "/orbis/storage":
			if !isLocal || r.Header.Get("X-Orbis-Local") != "1" || ops == nil || ops.lease == nil {
				http.NotFound(w, r)
				return
			}
			if e := ops.lease.Check(); e != nil {
				jsonError(w, 503, "Armazenamento central indisponível. Nenhum dado local alternativo foi aberto.")
				return
			}
			if r.Method == http.MethodGet {
				jsonReply(w, map[string]any{"path": ops.dataDir, "external": !filepathSame(ops.dataDir, filepath.Join(ops.profileDir, "data"))})
				return
			}
			if r.Method != http.MethodPost {
				jsonError(w, 405, "Método não permitido")
				return
			}
			var body struct {
				Folder  string `json:"folder"`
				Confirm bool   `json:"confirm"`
			}
			r.Body = http.MaxBytesReader(w, r.Body, 8192)
			defer r.Body.Close()
			dec := json.NewDecoder(r.Body)
			dec.DisallowUnknownFields()
			if dec.Decode(&body) != nil || dec.Decode(new(any)) != io.EOF || !body.Confirm {
				jsonError(w, 400, "Escolha e confirme a pasta central.")
				return
			}
			if !filepath.IsAbs(body.Folder) || WithinProfile(body.Folder, ops.profileDir) {
				jsonError(w, 400, "Escolha uma pasta existente fora do perfil privado Orbis.")
				return
			}
			if !ops.acquireBackup(r.Context()) {
				jsonError(w, 409, "Aguarde o término das operações de sincronização.")
				return
			}
			defer ops.gate.Unlock()
			if e := ops.lease.Check(); e != nil {
				jsonError(w, 503, "Armazenamento central indisponível.")
				return
			}
			result, e := storage.Select(ops.profileDir, ops.dataDir, body.Folder, ops.hostID)
			if e != nil {
				jsonError(w, 400, e.Error())
				return
			}
			// Selection is only published by Select after verification; no API
			// operations may reach the old data between success and shutdown.
			ops.closing.Store(true)
			jsonReply(w, map[string]any{"path": result.Path, "files": result.Files, "bytes": result.Bytes, "restartRequired": true})
			go func() { time.Sleep(300 * time.Millisecond); stop() }()
			return
		case "/orbis/backup":
			if !isLocal || r.Header.Get("X-Orbis-Local") != "1" || ops == nil {
				http.NotFound(w, r)
				return
			}
			if r.Method == http.MethodGet {
				jsonReply(w, map[string]any{"available": true, "mode": "snapshot", "suggestedFolders": []string{}})
				return
			}
			if r.Method != http.MethodPost {
				jsonError(w, 405, "Método não permitido")
				return
			}
			var request struct {
				Folder  string `json:"folder"`
				Confirm bool   `json:"confirm"`
			}
			r.Body = http.MaxBytesReader(w, r.Body, 8192)
			defer r.Body.Close()
			decoder := json.NewDecoder(r.Body)
			decoder.DisallowUnknownFields()
			if decoder.Decode(&request) != nil || decoder.Decode(new(any)) != io.EOF || !request.Confirm {
				jsonError(w, 400, "Escolha e confirme a pasta de backup.")
				return
			}
			if !filepath.IsAbs(request.Folder) || WithinProfile(request.Folder, ops.profileDir) {
				jsonError(w, 400, "Use uma pasta absoluta existente fora do diretório privado do Orbis.")
				return
			}
			if !ops.acquireBackup(r.Context()) {
				jsonError(w, 409, "O workspace está ocupado. Aguarde o fim da transferência ou backup e tente novamente.")
				return
			}
			defer ops.gate.Unlock()
			if ops.lease == nil || ops.lease.Check() != nil {
				jsonError(w, 503, "Armazenamento central indisponível.")
				return
			}
			out, e := backup.Create(ops.dataDir, request.Folder)
			if e != nil {
				jsonError(w, 400, e.Error())
				return
			}
			jsonReply(w, out)
			return
		case "/orbis/stop", "/orbis/native/stop":
			if !isLocal || r.Method != http.MethodPost || r.Header.Get("X-Orbis-Local") != "1" {
				http.NotFound(w, r)
				return
			}
			// Native clients stop only the authenticated owner service. The
			// original web route remains for legacy browser hosts only.
			if r.URL.Path == "/orbis/native/stop" || inf.NativeHost {
				if !inf.NativeHost || inf.Token == "" || subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+inf.Token)) != 1 {
					jsonError(w, 401, "Sessão local inválida.")
					return
				}
			}
			if ops != nil {
				if !ops.gate.TryLock() {
					jsonError(w, 409, "Aguarde a transferência ou backup antes de encerrar.")
					return
				}
				ops.closing.Store(true)
				ops.gate.Unlock()
			}
			jsonReply(w, map[string]bool{"ok": true})
			go func() { time.Sleep(300 * time.Millisecond); stop() }()
			return
		case "/api.php":
			if r.Method != "GET" && r.Method != "POST" && r.Method != "HEAD" {
				http.Error(w, "Método recusado", 405)
				return
			}
			if ops != nil {
				if ops.closing.Load() || !ops.gate.TryRLock() {
					http.Error(w, "Workspace temporariamente ocupado com backup ou encerramento", http.StatusServiceUnavailable)
					return
				}
				defer ops.gate.RUnlock()
				if ops.lease == nil || ops.lease.Check() != nil {
					jsonError(w, 503, "Armazenamento central indisponível. Nenhuma base alternativa foi aberta.")
					return
				}
			}
			r.Body = http.MaxBytesReader(w, r.Body, 5<<20)
			rp.ServeHTTP(w, r)
			return
		}
		serveStatic(root, w, r)
	})
}
func serveStatic(root string, w http.ResponseWriter, r *http.Request) {
	if r.Method != "GET" && r.Method != "HEAD" {
		http.Error(w, "Método recusado", 405)
		return
	}
	name := strings.TrimPrefix(r.URL.Path, "/")
	if name == "" {
		name = "index.html"
	}
	if filepath.Base(name) != name || strings.HasPrefix(name, ".") || strings.ContainsAny(name, "\\:") || !allowedStatic(name) {
		http.NotFound(w, r)
		return
	}
	w.Header().Set("Cache-Control", "no-cache")
	if strings.HasSuffix(name, ".mjs") {
		w.Header().Set("Content-Type", "text/javascript; charset=utf-8")
	}
	// Serve only known static file types in exact root (no listings, PHP sources,
	// no storage or credentials). http.ServeFile handles byte range requests.
	http.ServeFile(w, r, filepath.Join(root, name))
}
func allowedStatic(name string) bool {
	switch strings.ToLower(filepath.Ext(name)) {
	case ".html", ".js", ".mjs", ".css", ".svg", ".png", ".jpg", ".ico", ".woff2", ".ttf", ".webp", ".txt", ".mp4", ".mp3", ".ogg", ".json":
		return true
	}
	return false
}
func Start(ctx context.Context, dir, runtimeDir, phpPath string, phpArgs []string, lanIPs []net.IP, localPort, lanPort int) (*Instance, error) {
	return start(ctx, dir, runtimeDir, phpPath, phpArgs, lanIPs, localPort, lanPort, false)
}

// StartHeadless shares the exact data, identity and network protocol with Start,
// but explicitly marks its local control surface as a native companion.
func StartHeadless(ctx context.Context, dir, runtimeDir, phpPath string, phpArgs []string, lanIPs []net.IP, localPort, lanPort int) (*Instance, error) {
	return start(ctx, dir, runtimeDir, phpPath, phpArgs, lanIPs, localPort, lanPort, true)
}
func start(ctx context.Context, dir, runtimeDir, phpPath string, phpArgs []string, lanIPs []net.IP, localPort, lanPort int, native bool) (*Instance, error) {
	if e := os.MkdirAll(dir, 0700); e != nil {
		return nil, e
	}
	// Acquire fixed local port before touching persistent state; double-click is
	// handled by opening the running instance, not starting a second PHP process.
	local, e := net.Listen("tcp4", fmt.Sprintf("127.0.0.1:%d", localPort))
	if e != nil {
		return nil, fmt.Errorf("porta local indisponível: %w", e)
	}
	var lease *storage.Lease
	fail := func(err error) (*Instance, error) {
		if lease != nil {
			lease.Close()
		}
		local.Close()
		return nil, err
	}
	id, e := ensureIdentity(dir, lanIPs)
	if e != nil {
		return fail(e)
	}
	pair, e := certPair(id)
	if e != nil {
		return fail(e)
	}
	hostID := digest(id.Cert)
	dataDir, e := storage.Load(dir, hostID)
	if e != nil {
		return fail(e)
	}
	lease, e = storage.Acquire(dataDir, hostID)
	if e != nil {
		return fail(e)
	}
	// Recheck persisted binding under exclusive lease: a mapped location
	// may have been replaced or disconnected between Load and Acquire.
	verifiedDir, verifyErr := storage.Load(dir, hostID)
	if verifyErr != nil || !filepathSame(dataDir, verifiedDir) {
		return fail(errors.New("Armazenamento central mudou durante a abertura. Nenhum banco foi inicializado."))
	}
	if e = lease.Check(); e != nil {
		return fail(e)
	}
	if e = prepareAndroidUpdate(runtimeDir, dataDir); e != nil {
		return fail(fmt.Errorf("não foi possível preparar a atualização Android: %w", e))
	}
	config := filepath.Join(dir, "config.php")
	if e = prepareConfig(config, digest([]byte(id.Token)), dataDir); e != nil {
		return fail(e)
	}
	phpRoot := filepath.Join(runtimeDir, "public")
	pL, e := net.Listen("tcp4", "127.0.0.1:0")
	if e != nil {
		return fail(e)
	}
	backendAddr := pL.Addr().String()
	pL.Close()
	args := append(append([]string{}, phpArgs...), "-S", backendAddr, "-t", phpRoot)
	php := exec.CommandContext(ctx, phpPath, args...)
	configureProcess(php)
	php.Dir = runtimeDir
	env := make([]string, 0, len(os.Environ())+2)
	for _, v := range os.Environ() {
		u := strings.ToUpper(v)
		if strings.HasPrefix(u, "MIRANDESK_CONFIG=") || strings.HasPrefix(u, "ORBIS_CONFIG=") || strings.HasPrefix(u, "PHP_CLI_SERVER_WORKERS=") || strings.HasPrefix(u, "PHPRC=") || strings.HasPrefix(u, "PHP_INI_SCAN_DIR=") {
			continue
		}
		env = append(env, v)
	}
	php.Env = append(env, "ORBIS_CONFIG="+config)
	php.Stdout = io.Discard
	php.Stderr = io.Discard
	if e = php.Start(); e != nil {
		return fail(fmt.Errorf("não foi possível iniciar PHP local: %w", e))
	}
	done := make(chan error, 1)
	go func() { done <- php.Wait(); close(done) }()
	cancelPHP := func() { _ = php.Process.Kill(); <-done }
	backend, _ := url.Parse("http://" + backendAddr)
	transport := http.DefaultTransport.(*http.Transport).Clone()
	transport.Proxy = nil
	c := &http.Client{Timeout: time.Second, Transport: transport}
	deadline := time.Now().Add(12 * time.Second)
	for {
		if e = lease.Check(); e != nil {
			cancelPHP()
			return fail(e)
		}
		req, _ := http.NewRequest("GET", backend.String()+"/api.php?action=session", nil)
		req.Header.Set("Authorization", "Bearer "+id.Token)
		resp, e := c.Do(req)
		if e == nil {
			resp.Body.Close()
			if resp.StatusCode == 200 {
				break
			}
			cancelPHP()
			return fail(fmt.Errorf("API local recusou início (HTTP %d)", resp.StatusCode))
		}
		select {
		case <-done:
			return fail(errors.New("PHP local encerrou. Instale o Microsoft Visual C++ Redistributable x64 se estiver ausente."))
		default:
		}
		if time.Now().After(deadline) {
			cancelPHP()
			return fail(errors.New("API local não iniciou"))
		}
		time.Sleep(120 * time.Millisecond)
	}
	c.CloseIdleConnections()
	inf := LocalInfo{Version: Version, NativeHost: native, Token: id.Token, Fingerprint: digest(id.Cert), PairingCodes: []PairingCode{}}
	type lane struct {
		net.Listener
		addr string
	}
	var listeners []lane
	for _, ip := range lanIPs {
		if !privateV4(ip) {
			continue
		}
		addr := net.JoinHostPort(ip.String(), fmt.Sprint(lanPort))
		l, e := net.Listen("tcp4", addr)
		if e != nil {
			continue
		}
		actual := l.Addr().String()
		url := "https://" + actual
		inf.PairingCodes = append(inf.PairingCodes, PairingCode{Address: url, Code: "orbis1|" + url + "|" + inf.Fingerprint + "|" + id.Token})
		listeners = append(listeners, lane{l, actual})
	}
	inst := &Instance{php: php, phpDone: done, Info: inf, lease: lease, LocalURL: "http://" + local.Addr().String() + "/", stop: make(chan struct{}, 1)}
	stop := func() {
		select {
		case inst.stop <- struct{}{}:
		default:
		}
	}
	team := newTeamManager(phpRoot, inst.LocalURL, dir)
	inst.teams = team
	ops := &operations{profileDir: dir, teams: team, dataDir: dataDir, hostID: hostID, lease: lease}
	inst.local = &http.Server{Handler: handler(phpRoot, backend, local.Addr().String(), true, inf, stop, ops), ReadHeaderTimeout: 10 * time.Second, IdleTimeout: 90 * time.Second, MaxHeaderBytes: 64 << 10}
	go inst.local.Serve(local)
	publicUpdates.status(true, true)
	for _, l := range listeners {
		server := &http.Server{Handler: handler(phpRoot, backend, l.addr, false, LocalInfo{}, stop, ops), TLSConfig: &tls.Config{Certificates: []tls.Certificate{pair}, MinVersion: tls.VersionTLS12}, ReadHeaderTimeout: 10 * time.Second, IdleTimeout: 90 * time.Second, MaxHeaderBytes: 64 << 10}
		inst.lane = append(inst.lane, server)
		go server.Serve(tls.NewListener(l.Listener, server.TLSConfig))
	}
	// Only a previously successful, DPAPI-protected invitation may trigger a
	// reconnect on startup. The independent home host remains available.
	if _, saved := team.state(); saved {
		reconnect, cancel := context.WithTimeout(ctx, 8*time.Second)
		if u, _, e := team.join(reconnect, ""); e == nil {
			inst.TeamURL = u
		}
		cancel()
	}
	return inst, nil
}
func (i *Instance) Wait(ctx context.Context) error {
	var e error
	select {
	case <-ctx.Done():
	case <-i.stop:
	case e = <-i.phpDone:
		if e == nil {
			e = errors.New("servidor local encerrou")
		}
	}
	shutdown, cancel := context.WithTimeout(context.Background(), 3*time.Second)
	defer cancel()
	if i.teams != nil {
		i.teams.close()
	}
	_ = i.local.Shutdown(shutdown)
	for _, s := range i.lane {
		_ = s.Shutdown(shutdown)
	}
	_ = i.php.Process.Kill()
	<-i.phpDone
	if i.lease != nil {
		i.lease.Close()
	}
	return e
}

// RunningInstance proves that the fixed loopback port belongs to this user's
// identity before opening the existing window on second launch.
type RunningHost struct {
	URL        string
	Version    string
	NativeHost bool
}

// RunningInstance only trusts a loopback host whose token matches the profile.
func RunningInstance(dir string, port int) RunningHost {
	id, e := ensureIdentityReadOnly(dir)
	if e != nil || id.Token == "" {
		return RunningHost{}
	}
	root := fmt.Sprintf("http://127.0.0.1:%d/", port)
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.Proxy = nil
	c := &http.Client{Timeout: time.Second, Transport: tr, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	defer c.CloseIdleConnections()
	req, _ := http.NewRequest("GET", root+"orbis/local", nil)
	req.Header.Set("X-Orbis-Local", "1")
	resp, e := c.Do(req)
	if e != nil {
		return RunningHost{}
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return RunningHost{}
	}
	var v LocalInfo
	if json.NewDecoder(io.LimitReader(resp.Body, 65536)).Decode(&v) != nil || subtle.ConstantTimeCompare([]byte(v.Token), []byte(id.Token)) != 1 {
		return RunningHost{}
	}
	addr := root
	if v.TeamURL != "" && isLoopbackTeamURL(v.TeamURL) {
		addr = v.TeamURL
	}
	// Earlier releases did not include the version in bootstrap. Their
	// public update route can identify 1.1.2; absent route means legacy.
	version := v.Version
	if version == "" {
		q, _ := http.NewRequest("GET", root+"orbis/update/status", nil)
		q.Header.Set("X-Orbis-Local", "1")
		if r, err := c.Do(q); err == nil {
			var state updateStatus
			if r.StatusCode == 200 && json.NewDecoder(io.LimitReader(r.Body, 65536)).Decode(&state) == nil {
				version = state.CurrentVersion
			}
			r.Body.Close()
		}
	}
	return RunningHost{URL: addr, Version: version, NativeHost: v.NativeHost}
}
func ensureIdentityReadOnly(dir string) (identity, error) {
	var i identity
	b, e := os.ReadFile(filepath.Join(dir, "identity.json"))
	if e != nil {
		return i, e
	}
	e = json.Unmarshal(b, &i)
	return i, e
}

// Admit explicit private IPv4 addresses only; never use arbitrary assigned hostnames.
func ParseLANAddress(s string) (net.IP, error) {
	v, e := netip.ParseAddr(s)
	if e != nil || !v.Is4() {
		return nil, errors.New("IP inválido")
	}
	ip := net.IP(v.AsSlice())
	if !privateV4(ip) {
		return nil, errors.New("use IP de rede privada")
	}
	return ip, nil
}

func isLoopbackTeamURL(s string) bool {
	u, e := url.Parse(s)
	if e != nil || u.Scheme != "http" || u.Hostname() != "127.0.0.1" || u.Port() == "" || u.User != nil || u.Path != "/" || u.RawQuery != "" || u.Fragment != "" {
		return false
	}
	p, e := strconv.Atoi(u.Port())
	return e == nil && p > 0 && p <= 65535
}

func filepathSame(a, b string) bool {
	pa, e1 := filepath.EvalSymlinks(a)
	pb, e2 := filepath.EvalSymlinks(b)
	if e1 != nil || e2 != nil {
		return false
	}
	rel, e := filepath.Rel(pa, pb)
	return e == nil && rel == "."
}
func prepareConfig(path, tokenHash, dataDir string) error {
	absolute, e := filepath.Abs(dataDir)
	if e != nil {
		return e
	}
	prefix := "<?php return ['token_sha256'=>'" + tokenHash + "','data_dir'=>"
	suffix := ",'initial_space_name'=>'Pessoal','quota_bytes'=>60*1073741824,'alert_bytes'=>15*1073741824];\n"
	prev := prefix + "__DIR__.'/data'" + suffix
	cfg := prefix + "base64_decode('" + base64.StdEncoding.EncodeToString([]byte(absolute)) + "')" + suffix
	b, e := os.ReadFile(path)
	if e == nil {
		old := string(b)
		if old == cfg {
			return nil
		}
		// Only the exact v1 legacy format or an exact previous generated v1.1
		// config bound to the same owner's token hash is eligible for migration.
		valid := old == prev
		lead := prefix + "base64_decode('"
		tail := "')" + suffix
		if strings.HasPrefix(old, lead) && strings.HasSuffix(old, tail) {
			enc := strings.TrimSuffix(strings.TrimPrefix(old, lead), tail)
			decoded, err := base64.StdEncoding.Strict().DecodeString(enc)
			valid = err == nil && filepath.IsAbs(string(decoded)) && !strings.ContainsRune(string(decoded), 0)
		}
		if !valid {
			return errors.New("Configuração local modificada ou incompatível com esta identidade. Nenhum dado foi alterado.")
		}
	} else if !os.IsNotExist(e) {
		return e
	}
	tmp, e := os.CreateTemp(filepath.Dir(path), "config-*.tmp")
	if e != nil {
		return e
	}
	defer os.Remove(tmp.Name())
	if _, e = tmp.Write([]byte(cfg)); e != nil {
		tmp.Close()
		return e
	}
	if e = tmp.Sync(); e != nil {
		tmp.Close()
		return e
	}
	if e = tmp.Close(); e != nil {
		return e
	}
	return os.Rename(tmp.Name(), path)
}
