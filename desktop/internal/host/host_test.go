package host

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/tls"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func TestPayloadContainment(t *testing.T) {
	var b bytes.Buffer
	w := zip.NewWriter(&b)
	f, _ := w.Create("public/index.html")
	f.Write([]byte("Orbis"))
	w.Close()
	d, e := ExtractPayload(t.TempDir(), b.Bytes())
	if e != nil {
		t.Fatal(e)
	}
	got, e := os.ReadFile(filepath.Join(d, "public", "index.html"))
	if e != nil || string(got) != "Orbis" {
		t.Fatal("payload did not extract")
	}
	b.Reset()
	w = zip.NewWriter(&b)
	f, _ = w.Create("../traversal")
	f.Write([]byte("bad"))
	w.Close()
	if _, e = ExtractPayload(t.TempDir(), b.Bytes()); e == nil {
		t.Fatal("traversal accepted")
	}
}
func TestIdentityAndNetwork(t *testing.T) {
	dir := t.TempDir()
	a, e := ensureIdentity(dir, nil)
	if e != nil {
		t.Fatal(e)
	}
	b, e := ensureIdentity(dir, []net.IP{net.ParseIP("192.168.1.2")})
	if e != nil {
		t.Fatal(e)
	}
	if a.Token == "" || a.Token != b.Token || digest(a.Cert) != digest(b.Cert) {
		t.Fatal("identity not persistent")
	}
	if len(a.Token) != 43 {
		t.Fatal("tokens must be 256-bit base64url")
	}
	for _, ip := range []string{"192.168.0.1", "172.16.2.3", "10.0.0.5"} {
		if _, e := ParseLANAddress(ip); e != nil {
			t.Fatal(ip, e)
		}
	}
	for _, ip := range []string{"127.0.0.1", "172.15.0.3", "172.32.1.1", "8.8.8.8", "::1", "evil.com"} {
		if _, e := ParseLANAddress(ip); e == nil {
			t.Fatal("unsafe LAN address", ip)
		}
	}
}
func TestRealPHPSync(t *testing.T) {
	php := os.Getenv("ORBIS_TEST_PHP")
	if php == "" {
		t.Skip("Set ORBIS_TEST_PHP to run PHP integration")
	}
	previousChecker := publicUpdates
	publicUpdates = &releaseChecker{fetch: func() (publicManifest, error) { return fixtureManifest(), nil }}
	defer func() { publicUpdates = previousChecker }()
	root := t.TempDir()
	pub := filepath.Join(root, "runtime", "public")
	if e := os.MkdirAll(pub, 0700); e != nil {
		t.Fatal(e)
	}
	api, e := os.ReadFile("../../../server/public/api.php")
	if e != nil {
		t.Fatal(e)
	}
	if e = os.WriteFile(filepath.Join(pub, "api.php"), api, 0600); e != nil {
		t.Fatal(e)
	}
	if e = os.WriteFile(filepath.Join(pub, "index.html"), []byte("Orbis integration"), 0600); e != nil {
		t.Fatal(e)
	}
	artifact := []byte("signed APK fixture")
	releaseDir := filepath.Join(root, "runtime", "releases")
	if e = os.Mkdir(releaseDir, 0700); e != nil {
		t.Fatal(e)
	}
	if e = os.WriteFile(filepath.Join(releaseDir, "update.apk"), artifact, 0600); e != nil {
		t.Fatal(e)
	}
	meta, _ := json.Marshal(androidUpdate{VersionName: "1.1.0", VersionCode: 10100, Bytes: len(artifact), SHA256: digest(artifact)})
	if e = os.WriteFile(filepath.Join(releaseDir, "update.json"), meta, 0600); e != nil {
		t.Fatal(e)
	}
	ips := PrivateAddresses()

	d := filepath.Join(root, "profile")
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	instance, e := Start(ctx, d, filepath.Join(root, "runtime"), php, []string{"-n", "-d", "display_errors=0"}, ips, 0, 0)
	if e != nil {
		t.Fatal(e)
	}
	stopped := false
	defer func() {
		if !stopped {
			cancel()
			instance.Wait(ctx)
		}
	}()
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.Proxy = nil
	c := &http.Client{Transport: tr, Timeout: 10 * time.Second}
	do := func(client *http.Client, method, uri, token, body, localHeader, origin, hostHeader string) (int, []byte) {
		t.Helper()
		req, e := http.NewRequest(method, uri, strings.NewReader(body))
		if e != nil {
			t.Fatal(e)
		}
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		if body != "" {
			req.Header.Set("Content-Type", "application/json")
		}
		if localHeader != "" {
			req.Header.Set("X-Orbis-Local", localHeader)
		}
		if origin != "" {
			req.Header.Set("Origin", origin)
		}
		if hostHeader != "" {
			req.Host = hostHeader
		}
		r, e := client.Do(req)
		if e != nil {
			t.Fatal(e)
		}
		defer r.Body.Close()
		b, e := io.ReadAll(r.Body)
		if e != nil {
			t.Fatal(e)
		}
		return r.StatusCode, b
	}
	local := instance.LocalURL
	_, portStr, _ := net.SplitHostPort(strings.TrimSuffix(strings.TrimPrefix(local, "http://"), "/"))
	var port int
	fmt.Sscanf(portStr, "%d", &port)
	if running := RunningInstance(d, port); running.URL != local || running.Version != Version {
		t.Fatalf("running host mismatch: %#v", running)
	}
	if running := RunningInstance(t.TempDir(), port); running.URL != "" {
		t.Fatal("foreign profile host accepted")
	}
	if code, _ := do(c, "GET", local+"orbis/update/status", "", "", "", "", ""); code == 200 {
		t.Fatal("public update route missing local header")
	}
	if code, _ := do(c, "GET", local+"orbis/update/status", "", "", "1", "https://evil.example", ""); code != 403 {
		t.Fatal("cross-origin update status")
	}
	if code, b := do(c, "GET", local+"orbis/update/status", "", "", "1", "", ""); code != 200 || !strings.Contains(string(b), "currentVersion") {
		t.Fatalf("update status %d %s", code, b)
	}
	if code, _ := do(c, "POST", local+"orbis/update/download", "", "{}", "1", "", ""); code != 400 {
		t.Fatal("download without confirmation")
	}
	status, b := do(c, "GET", local+"orbis/local", "", "", "1", "", "")
	if status != 200 {
		t.Fatalf("bootstrap: %d", status)
	}
	var info LocalInfo
	if e = json.Unmarshal(b, &info); e != nil || info.Token != instance.Info.Token || info.Version != Version {
		t.Fatal("bootstrap data invalid")
	}
	if code, _ := do(c, "GET", local+"api.php?action=update", "", "", "", "", ""); code == 200 {
		t.Fatal("anonymous update permitted")
	}
	if code, b := do(c, "GET", local+"api.php?action=update", info.Token, "", "", "", ""); code != 200 || !strings.Contains(string(b), "10100") {
		t.Fatalf("update metadata missing: %d %s", code, b)
	}
	if code, b := do(c, "GET", local+"api.php?action=apk", info.Token, "", "", "", ""); code != 200 || string(b) != string(artifact) {
		t.Fatalf("APK invalid: %d", code)
	}
	if code, _ := do(c, "GET", local+"releases/update.apk", info.Token, "", "", "", ""); code == 200 {
		t.Fatal("release exposed as public file")
	}

	if code, _ := do(c, "GET", local+"orbis/local", "", "", "", "", ""); code == 200 {
		t.Fatal("token leaked without header")
	}
	if code, _ := do(c, "GET", local+"orbis/local", "", "", "1", "https://evil.example", ""); code != 403 {
		t.Fatal("cross origin leak")
	}
	if code, _ := do(c, "GET", local+"orbis/local", "", "", "1", "", "evil.example"); code != 403 {
		t.Fatal("DNS rebind leak")
	}
	if code, _ := do(c, "GET", local+"identity.json", "", "", "", "", ""); code != 404 {
		t.Fatal("private data exposed")
	}
	if code, _ := do(c, "GET", local+"api.php?action=session", "", "", "", "", ""); code != 401 {
		t.Fatal("authentication absent")
	}
	var pc PairingCode
	var teamAddress string
	if len(info.PairingCodes) > 0 {
		pc = info.PairingCodes[0]
		teamAddress = pc.Address
	} else {
		// CI sandbox has only loopback. Exercise the actual LAN HTTP handler with a
		// real pinned TLS connection to a separate listener, injecting private peer
		// IP solely in this harness; production listener never admits loopback peers.
		id, e := ensureIdentityReadOnly(d)
		if e != nil {
			t.Fatal(e)
		}
		cert, e := certPair(id)
		if e != nil {
			t.Fatal(e)
		}
		ln, e := net.Listen("tcp4", "127.0.0.1:0")
		if e != nil {
			t.Fatal(e)
		}
		defer ln.Close()
		target, _ := url.Parse(local)
		h := handler(pub, target, ln.Addr().String(), false, LocalInfo{}, func() {}, nil)
		server := &http.Server{Handler: http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
			r.RemoteAddr = "192.168.1.50:55555"
			// Production parser rejects loopback as invitation host. In CI only,
			// tunnel exact synthetic private dial to the fixture's TLS listener.
			if r.Host == "192.168.1.15:39371" {
				r.Host = ln.Addr().String()
			}
			h.ServeHTTP(w, r)
		}), TLSConfig: &tls.Config{Certificates: []tls.Certificate{cert}, MinVersion: tls.VersionTLS12}}
		instance.teams.dial = func(ctx context.Context, network, addr string) (net.Conn, error) {
			if addr != "192.168.1.15:39371" {
				return nil, errors.New("unexpected dial")
			}
			return (&net.Dialer{}).DialContext(ctx, "tcp", ln.Addr().String())
		}
		teamAddress = "https://192.168.1.15:39371"
		go server.Serve(tls.NewListener(ln, server.TLSConfig))
		defer server.Close()
		address := "https://" + ln.Addr().String()
		pc = PairingCode{Address: address, Code: "orbis1|" + address + "|" + info.Fingerprint + "|" + info.Token}
		t.Log("Private interface unavailable; exercising actual LAN handler over pinned TLS on loopback with synthetic private peer")
	}
	fields := strings.Split(pc.Code, "|")
	if len(fields) != 4 || fields[1] != pc.Address || fields[2] != info.Fingerprint || fields[3] != info.Token {
		t.Fatal("invalid pairing code")
	}
	pinned := tr.Clone()
	pinned.TLSClientConfig = &tls.Config{InsecureSkipVerify: true, MinVersion: tls.VersionTLS12, VerifyConnection: func(s tls.ConnectionState) error {
		sum := sha256.Sum256(s.PeerCertificates[0].Raw)
		if hex.EncodeToString(sum[:]) != info.Fingerprint {
			return errors.New("pin mismatch")
		}
		return nil
	}}
	mobile := &http.Client{Transport: pinned, Timeout: 10 * time.Second}
	if code, _ := do(mobile, "GET", pc.Address+"/orbis/local", "", "", "1", "", ""); code != 404 {
		t.Fatal("LAN bootstrap exposed secret")
	}
	if code, _ := do(mobile, "GET", pc.Address+"/api.php?action=session", "badtoken", "", "", "", ""); code != 401 {
		t.Fatal("invalid token accepted")
	}
	status, b = do(c, "GET", local+"api.php?action=session", info.Token, "", "", "", "")
	if status != 200 {
		t.Fatal("local session", status)
	}
	var session struct {
		Spaces []struct {
			ID   string
			Name string
		}
	}
	if e = json.Unmarshal(b, &session); e != nil || len(session.Spaces) != 1 || session.Spaces[0].Name != "Pessoal" {
		t.Fatalf("session provisioning incorrect: %s", b)
	}
	sid := session.Spaces[0].ID
	status, b = do(c, "POST", local+"api.php?action=mutate&space="+sid, info.Token, `{"entity":"task","op":"upsert","item":{"title":"Tarefa do PC"}}`, "", "", "")
	if status != 200 {
		t.Fatalf("PC write failed %d %s", status, b)
	}
	status, b = do(mobile, "GET", pc.Address+"/api.php?action=state&space="+sid, info.Token, "", "", "", "")
	if status != 200 || !bytes.Contains(b, []byte("Tarefa do PC")) {
		t.Fatalf("phone could not sync %d %s", status, b)
	}
	status, b = do(mobile, "POST", pc.Address+"/api.php?action=mutate&space="+sid, info.Token, `{"entity":"task","op":"upsert","item":{"title":"Tarefa do celular"}}`, "", "", "")
	if status != 200 {
		t.Fatalf("phone write failed %d %s", status, b)
	}
	status, b = do(c, "GET", local+"api.php?action=state&space="+sid, info.Token, "", "", "", "")
	if status != 200 || !bytes.Contains(b, []byte("Tarefa do celular")) {
		t.Fatal("PC sync failed")
	}
	// Actual PHP-issued scoped member invite, joined via the Windows loopback
	// gateway and writing a shared record back through the pinned HTTPS host.
	status, b = do(c, "POST", local+"api.php?action=space_token", info.Token, `{"spaceId":"`+sid+`","role":"write","label":"Colega"}`, "", "", "")
	if status != 200 && status != 201 {
		t.Fatalf("member token creation failed %d %s", status, b)
	}
	var member struct {
		Token string `json:"token"`
	}
	if e = json.Unmarshal(b, &member); e != nil || member.Token == "" {
		t.Fatal("member token absent")
	}
	invite := "orbis1|" + teamAddress + "|" + info.Fingerprint + "|" + member.Token
	joinBody, _ := json.Marshal(map[string]string{"code": invite})
	status, b = do(c, "POST", local+"orbis/team/join", "", string(joinBody), "1", "", "")
	if status != 200 {
		t.Fatalf("real scoped join failed %d %s", status, b)
	}
	var join struct {
		URL string `json:"url"`
	}
	if e = json.Unmarshal(b, &join); e != nil || !isLoopbackTeamURL(join.URL) {
		t.Fatalf("invalid joined URL %s", b)
	}
	status, b = do(c, "GET", join.URL+"orbis/local", "", "", "1", "", "")
	var joined LocalInfo
	if status != 200 || json.Unmarshal(b, &joined) != nil || !joined.Team || joined.Token != member.Token || joined.HostURL != local {
		t.Fatal("joined credential scope invalid")
	}
	status, b = do(c, "POST", join.URL+"api.php?action=profile_update", member.Token, `{"name":"Colega","avatar":"planet"}`, "", "", "")
	if status != 200 {
		t.Fatalf("member profile update failed %d %s", status, b)
	}
	if denied, _ := do(c, "POST", join.URL+"api.php?action=kanban_columns&space="+sid, member.Token, `{}`, "", "", ""); denied != 403 {
		t.Fatal("member admin action accepted")
	}
	status, b = do(c, "POST", local+"api.php?action=kanban_columns&space="+sid, info.Token, `{"columns":[{"id":"todo","title":"A fazer","kind":"todo"},{"id":"doing","title":"Em andamento","kind":"doing"},{"id":"cccccccccccccccccccccccccccccccc","title":"Em revisão","kind":"doing"},{"id":"done","title":"Concluído","kind":"done"}],"moves":{}}`, "", "", "")
	if status != 200 {
		t.Fatalf("owner kanban columns failed %d %s", status, b)
	}
	status, b = do(c, "POST", join.URL+"api.php?action=mutate&space="+sid, member.Token, `{"entity":"task","op":"upsert","item":{"title":"Tarefa da equipe","status":"doing","kanbanColumnId":"cccccccccccccccccccccccccccccccc"}}`, "", "", "")
	if status != 200 {
		t.Fatalf("member write failed %d %s", status, b)
	}
	status, b = do(c, "GET", local+"api.php?action=state&space="+sid, info.Token, "", "", "", "")
	if status != 200 || !bytes.Contains(b, []byte("Tarefa da equipe")) || !bytes.Contains(b, []byte("Em revisão")) || !bytes.Contains(b, []byte("cccccccccccccccccccccccccccccccc")) {
		t.Fatal("member task or Kanban column not on host")
	}
	// Backup is only a local, explicit operation, and may never write into
	// the live profile. Archive includes committed records, not credentials.
	dest := filepath.Join(root, "drive-test")
	if e = os.Mkdir(dest, 0700); e != nil {
		t.Fatal(e)
	}
	status, b = do(c, "GET", local+"orbis/backup", "", "", "1", "", "")
	if status != 200 || !bytes.Contains(b, []byte("snapshot")) {
		t.Fatal("backup info missing")
	}
	if code, _ := do(mobile, "GET", pc.Address+"/orbis/backup", "", "", "1", "", ""); code != 404 {
		t.Fatal("LAN backup route exposed")
	}
	if code, _ := do(c, "GET", local+"orbis/backup", "", "", "", "", ""); code != 404 {
		t.Fatal("backup route lacks explicit header")
	}
	bad, _ := json.Marshal(map[string]any{"folder": dest, "confirm": false})
	if code, _ := do(c, "POST", local+"orbis/backup", "", string(bad), "1", "", ""); code != 400 {
		t.Fatal("unconfirmed backup accepted")
	}
	bad, _ = json.Marshal(map[string]any{"folder": d, "confirm": true})
	if code, _ := do(c, "POST", local+"orbis/backup", "", string(bad), "1", "", ""); code != 400 {
		t.Fatal("live profile destination accepted")
	}
	body, _ := json.Marshal(map[string]any{"folder": dest, "confirm": true})
	if code, _ := do(c, "POST", local+"orbis/backup", "", string(body), "1", "https://other.invalid", ""); code != 403 {
		t.Fatal("cross origin backup accepted")
	}
	status, b = do(c, "POST", local+"orbis/backup", "", string(body), "1", "", "")
	if status != 200 {
		t.Fatalf("local backup failed %d %s", status, b)
	}
	var backupResult struct {
		Path   string
		Bytes  int64
		SHA256 string
	}
	if e = json.Unmarshal(b, &backupResult); e != nil || backupResult.Path == "" || backupResult.Bytes <= 0 || len(backupResult.SHA256) != 64 {
		t.Fatalf("invalid backup result %s", b)
	}
	archive, e := zip.OpenReader(backupResult.Path)
	if e != nil {
		t.Fatal(e)
	}
	var catalogFound bool
	for _, f := range archive.File {
		if strings.Contains(f.Name, "identity.json") || strings.Contains(f.Name, "config.php") || strings.Contains(f.Name, "index.lock") {
			t.Fatal("private identity included", f.Name)
		}
		if strings.HasSuffix(f.Name, "index.json") {
			in, e := f.Open()
			if e != nil {
				t.Fatal(e)
			}
			content, e := io.ReadAll(in)
			in.Close()
			if e != nil {
				t.Fatal(e)
			}
			if !bytes.Contains(content, []byte("Tarefa do celular")) || bytes.Contains(content, []byte(info.Token)) {
				t.Fatal("backup catalog incorrect")
			}
			catalogFound = true
		}
	}
	archive.Close()
	if !catalogFound {
		t.Fatal("backup missing catalog")
	}
	wrong := tr.Clone()
	wrong.TLSClientConfig = &tls.Config{InsecureSkipVerify: true, VerifyConnection: func(tls.ConnectionState) error { return errors.New("pin mismatch") }}
	if _, e = (&http.Client{Transport: wrong, Timeout: 3 * time.Second}).Get(pc.Address); e == nil {
		t.Fatal("invalid pin failed open")
	}
	// Move complete verified central data to a fresh simulated NAS parent.
	// Existing local profile and token database must stay unchanged.
	nas := filepath.Join(root, "nas")
	if e = os.Mkdir(nas, 0700); e != nil {
		t.Fatal(e)
	}
	oldIndex, e := os.ReadFile(filepath.Join(d, "data", "index.json"))
	if e != nil {
		t.Fatal(e)
	}
	status, b = do(c, "GET", local+"orbis/storage", "", "", "1", "", "")
	if status != 200 || !bytes.Contains(b, []byte(`"external":false`)) {
		t.Fatal("local storage info wrong")
	}
	bad, _ = json.Marshal(map[string]any{"folder": nas, "confirm": false})
	if code, _ := do(c, "POST", local+"orbis/storage", "", string(bad), "1", "", ""); code != 400 {
		t.Fatal("unconfirmed storage accepted")
	}
	move, _ := json.Marshal(map[string]any{"folder": nas, "confirm": true})
	status, b = do(c, "POST", local+"orbis/storage", "", string(move), "1", "", "")
	if status != 200 {
		t.Fatalf("NAS move failed %d %s", status, b)
	}
	var moved struct {
		Path            string `json:"path"`
		RestartRequired bool   `json:"restartRequired"`
	}
	if e = json.Unmarshal(b, &moved); e != nil || !moved.RestartRequired || moved.Path == "" {
		t.Fatalf("bad migration result %s", b)
	}
	if e = instance.Wait(ctx); e != nil {
		t.Fatal(e)
	}
	stopped = true
	cancel()
	oldAfter, e := os.ReadFile(filepath.Join(d, "data", "index.json"))
	if e != nil || !bytes.Equal(oldAfter, oldIndex) {
		t.Fatal("old data altered by migration")
	}
	ctx2, cancel2 := context.WithCancel(context.Background())
	defer cancel2()
	restart, e := Start(ctx2, d, filepath.Join(root, "runtime"), php, []string{"-n"}, ips, 0, 0)
	if e != nil {
		t.Fatal(e)
	}
	defer restart.Wait(ctx2)
	if restart.Info.Token != info.Token || restart.Info.Fingerprint != info.Fingerprint {
		t.Fatal("identity changed")
	}
	status, b = do(c, "GET", restart.LocalURL+"api.php?action=state&space="+sid, info.Token, "", "", "", "")
	if status != 200 || !bytes.Contains(b, []byte("Tarefa do celular")) {
		t.Fatal("data lost after restart")
	}
	status, b = do(c, "GET", restart.LocalURL+"orbis/storage", "", "", "1", "", "")
	if status != 200 || !bytes.Contains(b, []byte(`"external":true`)) {
		t.Fatal("NAS path not used after restart")
	}
	status, b = do(c, "GET", restart.LocalURL+"api.php?action=state&space="+sid, member.Token, "", "", "", "")
	if status != 200 || !bytes.Contains(b, []byte("Tarefa da equipe")) {
		t.Fatal("member token or task lost migrating NAS")
	}
	status, b = do(c, "POST", restart.LocalURL+"api.php?action=mutate&space="+sid, member.Token, `{"entity":"task","op":"upsert","item":{"title":"Tarefa após NAS"}}`, "", "", "")
	if status != 200 {
		t.Fatalf("write to NAS data failed %d %s", status, b)
	}
	oldAfter, e = os.ReadFile(filepath.Join(d, "data", "index.json"))
	if e != nil || !bytes.Equal(oldAfter, oldIndex) {
		t.Fatal("old data received new writes")
	}
	// Unavailable volume cannot be silently bootstrapped or fall back to old
	// local profile; rename marker to simulate a disconnected/mapped drive.
	marker := filepath.Join(moved.Path, ".orbis-owner.json")
	if e = os.Rename(marker, marker+".unavailable"); e != nil {
		t.Fatal(e)
	}
	status, _ = do(c, "GET", restart.LocalURL+"api.php?action=state&space="+sid, info.Token, "", "", "", "")
	if status != 503 {
		t.Fatal("unavailable NAS not refused")
	}
	if e = os.Rename(marker+".unavailable", marker); e != nil {
		t.Fatal(e)
	}
	// Stop via guarded desktop endpoint, not LAN.
	if code, _ := do(c, "POST", restart.LocalURL+"orbis/stop", "", "", "1", "", ""); code != 200 {
		t.Fatal("stop failed")
	}
	cancel2()
}
