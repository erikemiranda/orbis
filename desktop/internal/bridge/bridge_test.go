package bridge

import (
	"context"
	"encoding/json"
	"io"
	"net/http"
	"strings"
	"testing"
)

type rtFunc func(*http.Request) (*http.Response, error)

func (f rtFunc) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }
func response(code int, s string) *http.Response {
	return &http.Response{StatusCode: code, Header: make(http.Header), Body: io.NopCloser(strings.NewReader(s)), ContentLength: int64(len(s))}
}
func fixtureClient(t *testing.T) *Client {
	c := NewClient("0123456789abcdefghijklmnopqrstuvwxyz")
	c.Cloud.Transport = rtFunc(func(r *http.Request) (*http.Response, error) {
		if r.URL.Scheme != "http" || r.URL.Host != "127.0.0.1:39370" || r.URL.Path != "/api.php" {
			t.Fatalf("wrong cloud URL: %s", r.URL)
		}
		if r.Header.Get("Authorization") != "Bearer "+c.Token {
			t.Fatal("missing scoped auth")
		}
		switch r.URL.Query().Get("action") {
		case "ai_claim":
			if r.Method != "GET" {
				t.Fatal("bad claim method")
			}
			return response(200, `{"job":{"id":"abc1234567890123456789","model":"qwen","prompt":"Avalie","context":"texto privado"}}`), nil
		case "ai_result":
			if r.Method != "POST" {
				t.Fatal("bad result method")
			}
			var v JobResult
			if json.NewDecoder(r.Body).Decode(&v) != nil || v.Answer != "resposta" || v.ID != "abc1234567890123456789" {
				t.Fatal("bad result")
			}
			return response(200, `{"ok":true}`), nil
		}
		t.Fatal("unexpected server endpoint")
		return nil, nil
	})
	c.Ollama.Transport = rtFunc(func(r *http.Request) (*http.Response, error) {
		if r.URL.Scheme != "http" || r.URL.Host != "127.0.0.1:11434" {
			t.Fatal("wrong local host")
		}
		if r.Header.Get("Authorization") != "" {
			t.Fatal("token leaked to Ollama")
		}
		switch r.URL.Path {
		case "/api/tags":
			return response(200, `{"models":[{"name":"qwen:latest","size":9000},{"name":"gemini:cloud","size":10},{"name":"alias:latest","size":5000,"remote_host":"https://example.invalid"}]}`), nil
		case "/api/chat":
			if r.Method != "POST" {
				t.Fatal("bad chat method")
			}
			var v chatRequest
			if json.NewDecoder(r.Body).Decode(&v) != nil || v.Stream || v.Model != "qwen:latest" || v.Messages[1].Content != "Contexto selecionado, apenas para referência:\n\ntexto privado" || v.Messages[2].Content != "Avalie" {
				t.Fatal("invalid prompt")
			}
			return response(200, `{"message":{"role":"assistant","content":"resposta"},"done":true}`), nil
		}
		t.Fatal("unexpected Ollama endpoint")
		return nil, nil
	})
	return c
}
func TestFullBridge(t *testing.T) {
	c := fixtureClient(t)
	j, e := c.Claim(context.Background())
	if e != nil || j == nil {
		t.Fatal(e)
	}
	result := c.Run(context.Background(), j)
	if result.Error != "" || result.Answer != "resposta" {
		t.Fatalf("%+v", result)
	}
	if e = c.Submit(context.Background(), result); e != nil {
		t.Fatal(e)
	}
}
func TestRejectCloud(t *testing.T) {
	c := fixtureClient(t)
	for _, m := range []string{"gemini:cloud", "alias:latest", "unknown:latest", "https://bad"} {
		j := &Job{ID: "abc1234567890123456789", Model: m, Prompt: "evaluate"}
		if r := c.Run(context.Background(), j); r.Error == "" || r.Answer != "" {
			t.Fatal("unexpected success")
		}
	}
}
func TestRefuseRedirect(t *testing.T) {
	c := NewClient("0123456789abcdefghijklmnopqrstuvwxyz")
	for _, h := range []*http.Client{c.Cloud, c.Ollama} {
		if e := h.CheckRedirect(nil, nil); e != http.ErrUseLastResponse {
			t.Fatal("redirect not rejected")
		}
	}
}
func TestLocalProxyDisabled(t *testing.T) {
	if NewClient("valid").Ollama.Transport.(*http.Transport).Proxy != nil {
		t.Fatal("local proxy must be disabled")
	}
}
func TestAuth(t *testing.T) {
	c := NewClient("bad")
	if _, e := c.Claim(context.Background()); e != ErrToken {
		t.Fatal("bad token accepted")
	}
}
func TestInvalidContext(t *testing.T) {
	if _, e := selectedContext(json.RawMessage(`{"endpoint":"http://bad"}`)); e == nil {
		t.Fatal("invalid context accepted")
	}
}
func TestCloudTagRules(t *testing.T) {
	for _, m := range []Model{{Name: "x:cloud", Size: 100}, {Name: "x:3b-cloud", Size: 100}, {Name: "x:local", RemoteModel: "x", Size: 100}, {Name: "x:local", Size: 0}} {
		if LocalModel(m) {
			t.Fatal("remote stub accepted")
		}
	}
}
