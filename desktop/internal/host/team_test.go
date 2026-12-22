package host

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

type memoryTeamStore struct{ v string }

func (s *memoryTeamStore) Load() (string, error) {
	if s.v == "" {
		return "", os.ErrNotExist
	}
	return s.v, nil
}
func (s *memoryTeamStore) Save(v string) error { s.v = v; return nil }
func (s *memoryTeamStore) Clear() error        { s.v = ""; return nil }

const testScope = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
const testMember = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFG"

func TestTeamInviteParsing(t *testing.T) {
	pin := strings.Repeat("a", 64)
	makeCode := func(address string) string { return "orbis1|" + address + "|" + pin + "|" + testMember }
	for _, good := range []string{"https://192.168.1.2:39371", "https://172.16.0.1:39371", "https://10.1.1.1:39371/"} {
		if _, e := parseInvitation(makeCode(good)); e != nil {
			t.Fatal(good, e)
		}
	}
	for _, bad := range []string{"http://192.168.1.2:39371", "https://8.8.8.8:39371", "https://127.0.0.1:39371", "https://192.168.1.2", "https://192.168.1.2:0", "https://192.168.1.2:65536", "https://192.168.1.2:39371/api.php", "https://192.168.1.2:39371/?token=secret", "https://192.168.1.2:39371/#frag", "https://a@192.168.1.2:39371", "https://[::ffff:192.168.1.2]:39371", "https://012.2.3.4:39371", "https://host.local:39371"} {
		if _, e := parseInvitation(makeCode(bad)); e == nil {
			t.Fatal("unsafe invite", bad)
		}
	}
}
func TestJoinedProxy(t *testing.T) {
	var requests atomic.Int32
	var owner atomic.Bool
	var redirect atomic.Bool
	var readRole atomic.Bool
	team := httptest.NewTLSServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		requests.Add(1)
		if r.Host != "192.168.1.15:39371" || r.URL.Path != "/api.php" || r.Header.Get("Authorization") != "Bearer "+testMember {
			http.Error(w, "bad request", 400)
			return
		}
		if r.Header.Get("Origin") != "" || r.Header.Get("Cookie") != "" || r.Header.Get("X-Orbis-Local") != "" {
			t.Error("local credential headers forwarded")
		}
		action := r.URL.Query().Get("action")
		if action == "widget_session" {
			role := "write"
			if owner.Load() {
				role = "owner"
			}
			if readRole.Load() {
				role = "read"
			}
			json.NewEncoder(w).Encode(map[string]any{"role": role, "spaces": []map[string]string{{"id": testScope, "name": "Equipe"}}})
			return
		}
		if action == "team_members" {
			json.NewEncoder(w).Encode(map[string]any{"members": []map[string]string{{"id": "owner", "role": "owner"}}})
			return
		}
		if redirect.Load() {
			http.Redirect(w, r, "https://evil.example/private", 302)
			return
		}
		if action == "state" || action == "mutate" || action == "profile_update" {
			w.Header().Set("Set-Cookie", "remote=secret")
			json.NewEncoder(w).Encode(map[string]bool{"ok": true})
			return
		}
		http.Error(w, "unexpected", 500)
	}))
	defer team.Close()
	sum := sha256.Sum256(team.Certificate().Raw)
	code := "orbis1|https://192.168.1.15:39371|" + hex.EncodeToString(sum[:]) + "|" + testMember
	dir := t.TempDir()
	root := filepath.Join(dir, "public")
	os.Mkdir(root, 0700)
	os.WriteFile(filepath.Join(root, "index.html"), []byte("LOCAL UI"), 0600)
	os.WriteFile(filepath.Join(root, "app.js"), []byte("const local=true;"), 0600)
	store := &memoryTeamStore{}
	manager := &teamManager{root: root, hostURL: "http://127.0.0.1:39370/", store: store, dial: func(ctx context.Context, network, addr string) (net.Conn, error) {
		if addr != "192.168.1.15:39371" {
			return nil, errors.New("unexpected dial")
		}
		return (&net.Dialer{}).DialContext(ctx, "tcp", team.Listener.Addr().String())
	}}
	defer manager.close()
	ctx, cancel := context.WithTimeout(context.Background(), 5*time.Second)
	defer cancel()
	bad := strings.Replace(code, hex.EncodeToString(sum[:]), strings.Repeat("f", 64), 1)
	if _, _, e := manager.join(ctx, bad); e == nil {
		t.Fatal("wrong pin accepted")
	}
	if requests.Load() != 0 {
		t.Fatal("token sent before verifying cert")
	}
	owner.Store(true)
	if _, _, e := manager.join(ctx, code); e == nil {
		t.Fatal("owner invitation accepted")
	}
	owner.Store(false)
	local, saved, e := manager.join(ctx, code)
	if e != nil || !saved || store.v != code {
		t.Fatal("valid scoped invitation failed", e)
	}
	c := &http.Client{Timeout: 3 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
	call := func(method, path, token, origin, fetchSite string, localHeader bool) (int, string, http.Header) {
		req, _ := http.NewRequest(method, local+path, strings.NewReader("{}"))
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		if origin != "" {
			req.Header.Set("Origin", origin)
		}
		if fetchSite != "" {
			req.Header.Set("Sec-Fetch-Site", fetchSite)
		}
		if fetchSite == "same-site" && path == "" {
			req.Header.Set("Sec-Fetch-Mode", "navigate")
			req.Header.Set("Sec-Fetch-Dest", "document")
		}
		if localHeader {
			req.Header.Set("X-Orbis-Local", "1")
		}
		req.Header.Set("Cookie", "local=secret")
		resp, e := c.Do(req)
		if e != nil {
			t.Fatal(e)
		}
		defer resp.Body.Close()
		b, _ := io.ReadAll(resp.Body)
		return resp.StatusCode, string(b), resp.Header
	}
	n, b, _ := call("GET", "", "", "", "same-site", false)
	if n != 200 || b != "LOCAL UI" {
		t.Fatalf("cross-port navigation failed %d %s", n, b)
	}
	n, b, _ = call("GET", "orbis/local", "", "", "", true)
	if n != 200 {
		t.Fatal(n, b)
	}
	var info LocalInfo
	if json.Unmarshal([]byte(b), &info) != nil || !info.Team || info.HostURL != manager.hostURL || info.Token != testMember || len(info.PairingCodes) != 0 {
		t.Fatal("bootstrap wrong")
	}
	if n, _, _ := call("GET", "orbis/local", "", "", "", false); n != 404 {
		t.Fatal("missing header accepted")
	}
	if n, _, _ := call("GET", "orbis/local", "", "http://127.0.0.1:39370", "same-site", true); n != 403 {
		t.Fatal("cross-port bootstrap token leaked")
	}
	before := requests.Load()
	previousChecker := publicUpdates
	publicUpdates = &releaseChecker{fetch: func() (publicManifest, error) { return fixtureManifest(), nil }}
	defer func() { publicUpdates = previousChecker }()
	if n, b, _ := call("GET", "orbis/update/status", testMember, "", "", true); n != 200 || !strings.Contains(b, `"downloadAllowed":false`) {
		t.Fatal("joined public status invalid", n, b)
	}
	for _, p := range []string{"orbis/update/download", "orbis/backup", "orbis/stop", "orbis/team/join", "orbis/team/leave", "orbis/storage", "api.php?action=space_create", "api.php?action=space_token", "api.php?action=chat_channels&space=" + testScope, "api.php?action=manager_report&space=" + testScope, "api.php?action=update", "api.php?action=ai_submit&space=" + testScope, "api.php?action=state&space=" + strings.Repeat("b", 32)} {
		if n, _, _ := call("POST", p, testMember, "", "", true); n != 403 && n != 404 {
			t.Fatalf("forbidden %s: %d", p, n)
		}
	}
	if n, _, _ := call("GET", "api.php?action=manager_report&space="+testScope, testMember, "", "", false); n != 403 {
		t.Fatal("member manager report accepted")
	}
	if n, _, _ := call("GET", "api.php?action=state&space="+testScope, "wrong", "", "", false); n != 401 {
		t.Fatal("wrong bearer accepted")
	}
	if requests.Load() != before {
		t.Fatal("forbidden request reached LAN")
	}
	if n, b, h := call("GET", "api.php?action=state&space="+testScope, testMember, "", "", false); n != 200 || !strings.Contains(b, "\"ok\":true") || h.Get("Set-Cookie") != "" {
		t.Fatal("scoped proxy failed")
	}
	if n, _, _ := call("POST", "api.php?action=kanban_columns&space="+testScope, testMember, "", "", false); n != 403 {
		t.Fatal("writer admin kanban update accepted")
	}
	if n, _, _ := call("POST", "api.php?action=mutate&space="+testScope, testMember, "", "", false); n != 200 {
		t.Fatal("write denied")
	}
	redirect.Store(true)
	if n, _, h := call("GET", "api.php?action=state&space="+testScope, testMember, "", "", false); n != 503 || h.Get("Location") != "" {
		t.Fatal("redirect leaked")
	}
	redirect.Store(false)
	readRole.Store(true)
	newURL, _, e := manager.join(ctx, "")
	if e != nil {
		t.Fatal("saved reconnect", e)
	}
	local = newURL
	if n, _, _ := call("POST", "api.php?action=kanban_columns&space="+testScope, testMember, "", "", false); n != 403 {
		t.Fatal("reader kanban update accepted")
	}
	if n, _, _ := call("POST", "api.php?action=mutate&space="+testScope, testMember, "", "", false); n != 403 {
		t.Fatal("read role write accepted")
	}
	if n, _, _ := call("POST", "api.php?action=profile_update", testMember, "", "", false); n != 200 {
		t.Fatal("read member profile update denied")
	}
	if e = manager.leave(); e != nil {
		t.Fatal(e)
	}
	if store.v != "" {
		t.Fatal("saved invitation not cleared")
	}
	if u, s := manager.state(); u != "" || s {
		t.Fatal(fmt.Sprintf("left session not cleared: %s %v", u, s))
	}
}
