package host

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"
)

func TestHeadlessClassification(t *testing.T) {
	cases := []struct {
		r    RunningHost
		want int
	}{
		{RunningHost{}, HeadlessNotRunning},
		{RunningHost{URL: "http://127.0.0.1:39370/", Version: "1.1.1", NativeHost: true}, HeadlessConflict},
		{RunningHost{URL: "http://127.0.0.1:39370/", Version: Version}, HeadlessConflict},
		{RunningHost{URL: "http://127.0.0.1:39370/", Version: Version, NativeHost: true}, HeadlessOK},
	}
	for _, c := range cases {
		if got := ClassifyHeadless(c.r); got != c.want {
			t.Fatalf("got %d want %d", got, c.want)
		}
	}
}

func TestNativeHeadlessLifecycle(t *testing.T) {
	php := os.Getenv("ORBIS_TEST_PHP")
	if php == "" {
		t.Skip("Set ORBIS_TEST_PHP to run PHP integration")
	}
	checker := publicUpdates
	publicUpdates = &releaseChecker{fetch: func() (publicManifest, error) { return publicManifest{}, errors.New("test offline") }}
	defer func() { publicUpdates = checker }()
	root := t.TempDir()
	runtimeDir, profile := filepath.Join(root, "runtime"), filepath.Join(root, "profile")
	pub := filepath.Join(runtimeDir, "public")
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
	if e = os.WriteFile(filepath.Join(pub, "index.html"), []byte("unused"), 0600); e != nil {
		t.Fatal(e)
	}
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	instance, e := StartHeadless(ctx, profile, runtimeDir, php, []string{"-n", "-d", "display_errors=0"}, nil, 0, 0)
	if e != nil {
		t.Fatal(e)
	}
	done := make(chan error, 1)
	go func() { done <- instance.Wait(ctx) }()
	stopped := false
	defer func() {
		if !stopped {
			cancel()
			select {
			case <-done:
			case <-time.After(5 * time.Second):
				t.Error("headless process failed to stop")
			}
		}
	}()
	portStr := strings.TrimSuffix(strings.TrimPrefix(instance.LocalURL, "http://127.0.0.1:"), "/")
	port, e := strconv.Atoi(portStr)
	if e != nil {
		t.Fatal(e)
	}
	if got := ClassifyHeadless(RunningInstance(profile, port)); got != HeadlessOK {
		t.Fatal("native probe failed", got)
	}
	if got := ClassifyHeadless(RunningInstance(t.TempDir(), port)); got != HeadlessNotRunning {
		t.Fatal("wrong profile trusted", got)
	}
	if second, e := StartHeadless(ctx, profile, runtimeDir, php, nil, nil, port, 0); e == nil {
		second.Wait(ctx)
		t.Fatal("second host started")
	}
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.Proxy = nil
	c := &http.Client{Transport: tr, Timeout: 3 * time.Second}
	call := func(method, path, token, body, origin string) (int, []byte) {
		t.Helper()
		req, e := http.NewRequest(method, instance.LocalURL+path, strings.NewReader(body))
		if e != nil {
			t.Fatal(e)
		}
		req.Header.Set("X-Orbis-Local", "1")
		if token != "" {
			req.Header.Set("Authorization", "Bearer "+token)
		}
		if body != "" {
			req.Header.Set("Content-Type", "application/json")
		}
		if origin != "" {
			req.Header.Set("Origin", origin)
		}
		r, e := c.Do(req)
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
	status, data := call("GET", "orbis/local", "", "", "")
	var info LocalInfo
	if status != 200 || json.Unmarshal(data, &info) != nil || !info.NativeHost || info.Version != Version || info.Token != instance.Info.Token {
		t.Fatal("invalid native bootstrap")
	}
	status, data = call("GET", "api.php?action=session", info.Token, "", "")
	var sess struct{ Spaces []struct{ ID string } }
	if status != 200 || json.Unmarshal(data, &sess) != nil || len(sess.Spaces) != 1 {
		t.Fatal("native session failed", status)
	}
	sid := sess.Spaces[0].ID
	status, data = call("POST", "api.php?action=mutate&space="+sid, info.Token, `{"entity":"task","op":"upsert","item":{"title":"Native lifecycle task"}}`, "")
	if status != 200 {
		t.Fatalf("write failed %d %s", status, data)
	}
	// Simulated WPF window exits: releasing every HTTP connection must not
	// stop the independent service. Reconnect as a new native window.
	c.CloseIdleConnections()
	time.Sleep(30 * time.Millisecond)
	c = &http.Client{Transport: tr, Timeout: 3 * time.Second}
	status, data = call("GET", "api.php?action=state&space="+sid, info.Token, "", "")
	if status != 200 || !bytes.Contains(data, []byte("Native lifecycle task")) {
		t.Fatal("service failed after UI close")
	}
	if s, _ := call("POST", "orbis/native/stop", "", "", ""); s != 401 {
		t.Fatal("anonymous native stop accepted", s)
	}
	if s, _ := call("POST", "orbis/stop", "", "", ""); s != 401 {
		t.Fatal("legacy anonymous stop accepted on native host", s)
	}
	if s, _ := call("POST", "orbis/native/stop", "wrong", "", ""); s != 401 {
		t.Fatal("wrong stop token accepted", s)
	}
	if s, _ := call("POST", "orbis/native/stop", info.Token, "", "https://evil.example"); s != 403 {
		t.Fatal("cross-origin native stop accepted", s)
	}
	if s, _ := call("POST", "orbis/native/stop", info.Token, "", ""); s != 200 {
		t.Fatal("authenticated stop failed", s)
	}
	select {
	case e := <-done:
		if e != nil {
			t.Fatal(e)
		}
		stopped = true
	case <-time.After(6 * time.Second):
		t.Fatal("stop did not terminate service")
	}
	if got := ClassifyHeadless(RunningInstance(profile, port)); got != HeadlessNotRunning {
		t.Fatal("service still active", got)
	}
	// Re-open same profile; native companion must not create a new identity,
	// lose the committed task, or keep the storage lease across shutdown.
	instance, e = StartHeadless(ctx, profile, runtimeDir, php, []string{"-n", "-d", "display_errors=0"}, nil, port, 0)
	if e != nil {
		t.Fatal(e)
	}
	done = make(chan error, 1)
	go func() { done <- instance.Wait(ctx) }()
	stopped = false
	if instance.Info.Token != info.Token || instance.Info.Fingerprint != info.Fingerprint {
		t.Fatal("identity changed")
	}
	status, data = call("GET", "api.php?action=state&space="+sid, info.Token, "", "")
	if status != 200 || !bytes.Contains(data, []byte("Native lifecycle task")) {
		t.Fatal("data lost across native restart")
	}
	// Confirm the fixed port is exclusively held during this instance.
	if ln, e := net.Listen("tcp4", "127.0.0.1:"+portStr); e == nil {
		ln.Close()
		t.Fatal("port not exclusively held")
	}
	if s, _ := call("POST", "orbis/native/stop", info.Token, "", ""); s != 200 {
		t.Fatal("final stop failed")
	}
	select {
	case e := <-done:
		if e != nil {
			t.Fatal(e)
		}
		stopped = true
	case <-time.After(6 * time.Second):
		t.Fatal("final stop hung")
	}
}
