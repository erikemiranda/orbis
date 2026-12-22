package host

import (
	"context"
	"crypto/sha256"
	"crypto/subtle"
	"crypto/tls"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httputil"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
)

// An invitation conveys exactly one scoped credential and pins the LAN server.
// Public DNS, IPv6, loopback, paths, query strings and userinfo are disallowed.
type invitation struct {
	endpoint    *url.URL
	fingerprint [32]byte
	token, raw  string
}

var memberTokenRE = regexp.MustCompile(`^[A-Za-z0-9_-]{32,160}$`)
var scopeIDRE = regexp.MustCompile(`^(?:[a-f0-9]{32}|[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})$`)

func parseInvitation(code string) (inv invitation, err error) {
	code = strings.TrimSpace(code)
	if len(code) > 512 {
		return inv, errors.New("Convite inválido.")
	}
	p := strings.Split(code, "|")
	if len(p) != 4 || p[0] != "orbis1" || !memberTokenRE.MatchString(p[3]) || len(p[2]) != 64 || p[2] != strings.ToLower(p[2]) {
		return inv, errors.New("Convite inválido.")
	}
	u, e := url.Parse(p[1])
	if e != nil || u.Scheme != "https" || u.User != nil || u.Opaque != "" || u.RawQuery != "" || u.ForceQuery || u.Fragment != "" || u.RawFragment != "" || (u.Path != "" && u.Path != "/") || u.RawPath != "" {
		return inv, errors.New("Endereço do convite inválido.")
	}
	port, e := strconv.Atoi(u.Port())
	ip := net.ParseIP(u.Hostname())
	if e != nil || port < 1 || port > 65535 || ip == nil || !privateV4(ip) || u.Hostname() != ip.String() || u.Host != net.JoinHostPort(ip.String(), strconv.Itoa(port)) {
		return inv, errors.New("Use o código de um computador conectado à mesma rede privada.")
	}
	f, e := hex.DecodeString(p[2])
	if e != nil || len(f) != 32 {
		return inv, errors.New("Identidade criptográfica inválida.")
	}
	copy(inv.fingerprint[:], f)
	inv.endpoint = &url.URL{Scheme: "https", Host: u.Host}
	inv.token = p[3]
	inv.raw = code
	return inv, nil
}

type teamDial func(context.Context, string, string) (net.Conn, error)

func teamTransport(inv invitation, injected teamDial) *http.Transport {
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.Proxy = nil
	dial := injected
	if dial == nil {
		d := &net.Dialer{Timeout: 5 * time.Second, KeepAlive: 30 * time.Second}
		dial = d.DialContext
	}
	tr.DialContext = func(ctx context.Context, network, addr string) (net.Conn, error) {
		if addr != inv.endpoint.Host || (network != "tcp" && network != "tcp4") {
			return nil, errors.New("destino não autorizado")
		}
		return dial(ctx, "tcp4", addr)
	}
	tr.DialTLSContext = nil
	tr.TLSHandshakeTimeout = 5 * time.Second
	tr.ResponseHeaderTimeout = 120 * time.Second
	tr.MaxIdleConnsPerHost = 2
	// The self-signed leaf is user-authorized in the invitation. No CA fallback:
	// exactly the DER SHA-256 pin and valid lifetime are required.
	tr.TLSClientConfig = &tls.Config{MinVersion: tls.VersionTLS12, InsecureSkipVerify: true, VerifyConnection: func(s tls.ConnectionState) error {
		if len(s.PeerCertificates) == 0 {
			return errors.New("certificado ausente")
		}
		cert := s.PeerCertificates[0]
		got := sha256.Sum256(cert.Raw)
		if subtle.ConstantTimeCompare(got[:], inv.fingerprint[:]) != 1 {
			return errors.New("certificado não corresponde ao convite")
		}
		now := time.Now()
		if now.Before(cert.NotBefore) || now.After(cert.NotAfter) {
			return errors.New("certificado expirado")
		}
		return nil
	}}
	return tr
}

type teamSession struct {
	Role   string `json:"role"`
	Spaces []struct {
		ID   string `json:"id"`
		Name string `json:"name"`
	} `json:"spaces"`
}

func validateTeam(ctx context.Context, inv invitation, tr *http.Transport) (teamSession, error) {
	var session teamSession
	client := &http.Client{Transport: tr, Timeout: 8 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	endpoint := inv.endpoint.String() + "/api.php?action=widget_session"
	req, e := http.NewRequestWithContext(ctx, "GET", endpoint, nil)
	if e != nil {
		return session, e
	}
	req.Header.Set("Authorization", "Bearer "+inv.token)
	req.Header.Set("Accept", "application/json")
	resp, e := client.Do(req)
	if e != nil {
		return session, errors.New("Não foi possível validar o convite. Confirme que o computador da equipe está ligado, na mesma rede, e que o código está correto.")
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return session, errors.New("Convite recusado ou revogado pelo computador da equipe.")
	}
	data, e := io.ReadAll(io.LimitReader(resp.Body, 65537))
	if e != nil || len(data) > 65536 || json.Unmarshal(data, &session) != nil || (session.Role != "write" && session.Role != "read") || len(session.Spaces) != 1 || !scopeIDRE.MatchString(session.Spaces[0].ID) {
		return session, errors.New("Use um convite de membro da equipe, não o código de proprietário.")
	}
	// The scoped widget endpoint existed before Teams. Verify roster API
	// support as well before presenting a joined workspace to the user.
	rosterURL := inv.endpoint.String() + "/api.php?action=team_members&space=" + url.QueryEscape(session.Spaces[0].ID)
	rosterReq, e := http.NewRequestWithContext(ctx, "GET", rosterURL, nil)
	if e != nil {
		return session, e
	}
	rosterReq.Header.Set("Authorization", "Bearer "+inv.token)
	rosterReq.Header.Set("Accept", "application/json")
	rosterResp, e := client.Do(rosterReq)
	if e != nil {
		return session, errors.New("Não foi possível verificar a equipe.")
	}
	defer rosterResp.Body.Close()
	if rosterResp.StatusCode != 200 {
		return session, errors.New("A equipe não está disponível. Confirme que o computador anfitrião usa Orbis 1.1.0 ou superior.")
	}
	rosterBytes, e := io.ReadAll(io.LimitReader(rosterResp.Body, 524289))
	var roster struct {
		Members []json.RawMessage `json:"members"`
	}
	if e != nil || len(rosterBytes) > 524288 || json.Unmarshal(rosterBytes, &roster) != nil || len(roster.Members) < 1 {
		return session, errors.New("Equipe incompatível. Atualize o Orbis no computador anfitrião.")
	}
	return session, nil
}

type teamStore interface {
	Load() (string, error)
	Save(string) error
	Clear() error
}
type joinedTeam struct {
	server      *http.Server
	transport   *http.Transport
	localURL    string
	memberScope string
}
type teamManager struct {
	mu            sync.Mutex
	root, hostURL string
	store         teamStore
	active        *joinedTeam
	saved         bool
	closing       bool
	dial          teamDial // nil in production; injection only for TLS fixture.
}

func newTeamManager(root, hostURL, profileDir string) *teamManager {
	m := &teamManager{root: root, hostURL: hostURL, store: newTeamStore(filepath.Join(profileDir, "team-invitation.bin"))}
	if _, e := m.store.Load(); e == nil {
		m.saved = true
	}
	return m
}
func (m *teamManager) state() (string, bool) {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.active != nil {
		return m.active.localURL, m.saved
	}
	return "", m.saved
}
func (m *teamManager) join(ctx context.Context, code string) (string, bool, error) {
	// Keep a single joined surface; concurrent join/leave is serialized.
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.closing {
		return "", false, errors.New("O Orbis está encerrando.")
	}
	if strings.TrimSpace(code) == "" {
		var e error
		code, e = m.store.Load()
		if e != nil {
			return "", false, errors.New("Nenhum convite salvo. Cole o convite da equipe.")
		}
	}
	inv, e := parseInvitation(code)
	if e != nil {
		return "", false, e
	}
	tr := teamTransport(inv, m.dial)
	session, e := validateTeam(ctx, inv, tr)
	if e != nil {
		tr.CloseIdleConnections()
		return "", false, e
	}
	if ctx.Err() != nil {
		tr.CloseIdleConnections()
		return "", false, errors.New("Conexão cancelada.")
	}
	listener, e := net.Listen("tcp4", "127.0.0.1:0")
	if e != nil {
		tr.CloseIdleConnections()
		return "", false, errors.New("Não foi possível abrir o espaço da equipe neste computador.")
	}
	localURL := "http://" + listener.Addr().String() + "/"
	server := &http.Server{Handler: teamHandler(m.root, listener.Addr().String(), m.hostURL, inv, session, tr), ReadHeaderTimeout: 10 * time.Second, IdleTimeout: 90 * time.Second, MaxHeaderBytes: 64 << 10}
	next := &joinedTeam{server: server, transport: tr, localURL: localURL, memberScope: session.Spaces[0].ID}
	previous := m.active
	m.active = next
	go server.Serve(listener)
	if previous != nil {
		previous.close()
	}
	m.saved = m.store.Save(inv.raw) == nil
	// If replacing a previous saved code fails, never silently retain old invite.
	if !m.saved {
		_ = m.store.Clear()
	}
	return localURL, m.saved, nil
}
func (p *joinedTeam) close() {
	_ = p.server.Close()
	p.transport.CloseIdleConnections()
}
func (m *teamManager) leave() error {
	m.mu.Lock()
	defer m.mu.Unlock()
	if m.active != nil {
		m.active.close()
		m.active = nil
	}
	if e := m.store.Clear(); e != nil {
		return errors.New("Não foi possível remover o convite salvo; tente novamente.")
	}
	m.saved = false
	return nil
}
func (m *teamManager) close() {
	m.mu.Lock()
	defer m.mu.Unlock()
	m.closing = true
	if m.active != nil {
		m.active.close()
		m.active = nil
	}
}

// Method whitelisting is deliberately narrower than the remote PHP API. Both
// origin and exact member authorization are checked before any network access.
func teamActionAllowed(r *http.Request, scope, role string) bool {
	q := r.URL.Query()
	actions := q["action"]
	if len(actions) != 1 {
		return false
	}
	action := actions[0]
	if s, ok := q["space"]; ok && (len(s) != 1 || s[0] != scope) {
		return false
	}
	hasScope := len(q["space"]) == 1
	switch action {
	case "session", "widget_session", "storage":
		return r.Method == http.MethodGet
	case "state", "widget_tasks", "widget_calendar", "team_members":
		return hasScope && r.Method == http.MethodGet
	case "download", "thumbnail":
		return hasScope && (r.Method == http.MethodGet || r.Method == http.MethodHead)
	case "profile_update":
		return r.Method == http.MethodPost
	case "mutate", "task_complete", "upload_start", "upload_chunk", "upload_finish", "upload_cancel", "file_move", "file_trash", "file_restore", "file_purge":
		return role == "write" && hasScope && r.Method == http.MethodPost
	default:
		return false
	}
}
func teamHandler(root, expected, hostURL string, inv invitation, session teamSession, tr *http.Transport) http.Handler {
	origin := "http://" + expected
	rp := httputil.NewSingleHostReverseProxy(inv.endpoint)
	rp.Transport = tr
	oldDirector := rp.Director
	rp.Director = func(r *http.Request) {
		oldDirector(r)
		r.Host = inv.endpoint.Host
		r.Header.Set("Authorization", "Bearer "+inv.token)
		for _, h := range []string{"Origin", "Cookie", "X-Orbis-Local", "Forwarded", "X-Forwarded-For", "X-Forwarded-Host", "X-Forwarded-Proto", "Referer", "Proxy-Authorization", "Upgrade"} {
			r.Header.Del(h)
		}
	}
	rp.ModifyResponse = func(resp *http.Response) error {
		if resp.StatusCode >= 300 && resp.StatusCode < 400 {
			return errors.New("redirecionamento recusado")
		}
		// The joined origin serves only locally-bundled scripts; upstream cannot
		// plant browser cookies, redirect the window or mark the session cacheable.
		for _, h := range []string{"Set-Cookie", "Location", "Refresh", "Alt-Svc", "Access-Control-Allow-Origin", "Access-Control-Allow-Credentials", "Link"} {
			resp.Header.Del(h)
		}
		resp.Header.Set("Cache-Control", "no-store")
		resp.Header.Set("X-Content-Type-Options", "nosniff")
		return nil
	}
	rp.ErrorHandler = func(w http.ResponseWriter, _ *http.Request, _ error) {
		jsonError(w, 503, "Computador da equipe indisponível ou identidade não confirmada.")
	}
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !validHost(r.Host, expected) || !validOrigin(r, origin) || !loopbackRemote(r) {
			http.Error(w, "Acesso recusado", 403)
			return
		}
		w.Header().Set("Referrer-Policy", "no-referrer")
		w.Header().Set("X-Frame-Options", "DENY")
		w.Header().Set("X-Content-Type-Options", "nosniff")
		switch r.URL.Path {
		case "/orbis/update/status":
			handlePublicStatus(w, r, false)
			return
		case "/orbis/local":
			if r.Method != http.MethodGet || r.Header.Get("X-Orbis-Local") != "1" {
				http.NotFound(w, r)
				return
			}
			jsonReply(w, LocalInfo{Token: inv.token, PairingCodes: []PairingCode{}, Team: true, HostURL: hostURL})
			return
		case "/api.php":
			if subtle.ConstantTimeCompare([]byte(r.Header.Get("Authorization")), []byte("Bearer "+inv.token)) != 1 {
				jsonError(w, 401, "Sessão inválida.")
				return
			}
			if !teamActionAllowed(r, session.Spaces[0].ID, session.Role) {
				jsonError(w, 403, "Ação não autorizada para um membro da equipe.")
				return
			}
			r.Body = http.MaxBytesReader(w, r.Body, 5<<20)
			rp.ServeHTTP(w, r)
			return
		}
		// Expose no local control route from joined origin.
		if strings.HasPrefix(r.URL.Path, "/orbis/") {
			http.NotFound(w, r)
			return
		}
		serveStatic(root, w, r)
	})
}

// Used by Linux fixture only; never persists a secret insecurely on systems
// without Windows DPAPI.
type disabledTeamStore struct{}

func (disabledTeamStore) Load() (string, error) { return "", os.ErrNotExist }
func (disabledTeamStore) Save(string) error {
	return fmt.Errorf("cofre de credenciais não disponível")
}
func (disabledTeamStore) Clear() error { return nil }
