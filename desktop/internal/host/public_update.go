package host

import (
	"bytes"
	"context"
	"crypto/sha256"
	"debug/pe"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"
)

const versionCode = 10101
const publicManifestURL = "https://raw.githubusercontent.com/erikemiranda/orbis/main/releases/latest.json"
const releasePrefix = "https://github.com/erikemiranda/orbis/releases/download/v"
const maxWindowsRelease = 100 << 20

type releaseFile struct {
	File   string `json:"file"`
	Bytes  int64  `json:"bytes"`
	SHA256 string `json:"sha256"`
	URL    string `json:"url"`
}
type publicManifest struct {
	Schema      int         `json:"schema"`
	VersionName string      `json:"versionName"`
	VersionCode int         `json:"versionCode"`
	Android     releaseFile `json:"android"`
	Windows     releaseFile `json:"windows"`
}
type updateStatus struct {
	Status             string `json:"status"`
	CurrentVersion     string `json:"currentVersion"`
	CurrentVersionCode int    `json:"currentVersionCode"`
	LatestVersion      string `json:"latestVersion,omitempty"`
	LatestVersionCode  int    `json:"latestVersionCode,omitempty"`
	CheckedAt          string `json:"checkedAt,omitempty"`
	DownloadAllowed    bool   `json:"downloadAllowed"`
}

var releaseVersionRE = regexp.MustCompile(`^[0-9]{1,3}\.[0-9]{1,2}\.[0-9]{1,2}$`)
var releaseHashRE = regexp.MustCompile(`^[a-f0-9]{64}$`)

func validateManifest(m publicManifest) error {
	if m.Schema != 1 || m.VersionCode < 1 || !releaseVersionRE.MatchString(m.VersionName) {
		return errors.New("manifesto inválido")
	}
	var major, minor, patch int
	if _, e := fmt.Sscanf(m.VersionName, "%d.%d.%d", &major, &minor, &patch); e != nil || major*10000+minor*100+patch != m.VersionCode {
		return errors.New("versão inválida")
	}
	for suffix, f := range map[string]releaseFile{".exe": m.Windows, ".apk": m.Android} {
		name := "Orbis-" + m.VersionName + suffix
		if f.File != name || f.URL != releasePrefix+m.VersionName+"/"+name || f.Bytes < 1 || f.Bytes > maxWindowsRelease || !releaseHashRE.MatchString(f.SHA256) {
			return errors.New("arquivo de lançamento inválido")
		}
	}
	return nil
}
func safeAssetRedirect(u *url.URL) bool {
	if u.Scheme != "https" || u.User != nil || u.Port() != "" || u.Fragment != "" {
		return false
	}
	switch u.Hostname() {
	case "release-assets.githubusercontent.com", "objects.githubusercontent.com", "github-releases.githubusercontent.com":
		return true
	}
	return false
}
func updateClient(timeout time.Duration, asset bool) *http.Client {
	tr := http.DefaultTransport.(*http.Transport).Clone()
	tr.Proxy = nil
	tr.ResponseHeaderTimeout = 8 * time.Second
	tr.DisableCompression = true
	return &http.Client{Transport: tr, Timeout: timeout, CheckRedirect: func(r *http.Request, via []*http.Request) error {
		if !asset || len(via) > 3 || !safeAssetRedirect(r.URL) {
			return errors.New("redirecionamento não autorizado")
		}
		r.Header.Del("Authorization")
		r.Header.Del("Cookie")
		r.Header.Del("Referer")
		return nil
	}}
}

type releaseChecker struct {
	mu              sync.Mutex
	running         bool
	downloadRunning bool
	checked         time.Time
	started         time.Time
	m               publicManifest
	state           string
	fetch           func() (publicManifest, error)
}

var publicUpdates = &releaseChecker{fetch: fetchPublicManifest}

func fetchPublicManifest() (publicManifest, error) {
	var m publicManifest
	c := updateClient(12*time.Second, false)
	defer c.CloseIdleConnections()
	req, e := http.NewRequest("GET", publicManifestURL, nil)
	if e != nil {
		return m, e
	}
	req.Header.Set("Accept", "application/json")
	req.Header.Set("Cache-Control", "no-cache")
	r, e := c.Do(req)
	if e != nil {
		return m, e
	}
	defer r.Body.Close()
	if r.StatusCode != 200 {
		return m, errors.New("manifesto indisponível")
	}
	b, e := io.ReadAll(io.LimitReader(r.Body, 16385))
	if e != nil || len(b) > 16384 {
		return m, errors.New("manifesto inválido")
	}
	if e = json.Unmarshal(b, &m); e != nil {
		return m, e
	}
	return m, validateManifest(m)
}
func (c *releaseChecker) status(refresh, canDownload bool) updateStatus {
	c.mu.Lock()
	defer c.mu.Unlock()
	// Reopening the workspace requests a fresh check, but concurrent tabs or
	// rapid re-openings cannot trigger an unbounded number of outbound queries.
	if !c.running && (c.started.IsZero() || (refresh && time.Since(c.started) > 15*time.Second)) {
		c.running = true
		c.started = time.Now()
		c.state = "checking"
		go func() {
			m, e := c.fetch()
			c.mu.Lock()
			defer c.mu.Unlock()
			c.running = false
			c.checked = time.Now()
			if e != nil {
				c.state = "offline"
				c.m = publicManifest{}
				return
			}
			c.m = m
			if m.VersionCode > versionCode {
				c.state = "available"
			} else {
				c.state = "current"
			}
		}()
	}
	s := updateStatus{Status: c.state, CurrentVersion: Version, CurrentVersionCode: versionCode, LatestVersion: c.m.VersionName, LatestVersionCode: c.m.VersionCode, DownloadAllowed: canDownload && c.state == "available"}
	if !c.checked.IsZero() {
		s.CheckedAt = c.checked.UTC().Format(time.RFC3339)
	}
	return s
}
func (c *releaseChecker) download(ctx context.Context, folder, profile, data string) (map[string]any, error) {
	c.mu.Lock()
	if c.running || c.downloadRunning || c.state != "available" || c.m.VersionCode <= versionCode {
		c.mu.Unlock()
		return nil, errors.New("Nenhuma atualização verificada disponível.")
	}
	m := c.m
	c.downloadRunning = true
	c.mu.Unlock()
	defer func() { c.mu.Lock(); c.downloadRunning = false; c.mu.Unlock() }()
	if folder == "" {
		selected, e := downloadsFolder()
		if e != nil {
			return nil, errors.New("Informe uma pasta de download existente.")
		}
		folder = selected
	}
	if !filepath.IsAbs(folder) || WithinProfile(folder, profile) || WithinProfile(folder, data) {
		return nil, errors.New("Escolha uma pasta existente fora dos dados Orbis.")
	}
	dest, e := filepath.EvalSymlinks(folder)
	if e != nil {
		return nil, errors.New("Pasta de download não encontrada.")
	}
	st, e := os.Stat(dest)
	if e != nil || !st.IsDir() {
		return nil, errors.New("Pasta de download inválida.")
	}
	path := filepath.Join(dest, m.Windows.File)
	if _, e = os.Lstat(path); !os.IsNotExist(e) {
		return nil, errors.New("Já existe um arquivo com esse nome. Nenhum arquivo foi substituído.")
	}
	if e = validateManifest(m); e != nil {
		return nil, e
	}
	client := updateClient(120*time.Second, true)
	defer client.CloseIdleConnections()
	req, e := http.NewRequestWithContext(ctx, "GET", m.Windows.URL, nil)
	if e != nil {
		return nil, e
	}
	r, e := client.Do(req)
	if e != nil {
		return nil, errors.New("Não foi possível baixar a atualização.")
	}
	defer r.Body.Close()
	if r.StatusCode != 200 {
		return nil, errors.New("Arquivo de atualização indisponível.")
	}
	b, e := io.ReadAll(io.LimitReader(r.Body, m.Windows.Bytes+1))
	if e != nil {
		return nil, errors.New("Download interrompido.")
	}
	if e = saveVerifiedWindowsRelease(path, b, m.Windows); e != nil {
		return nil, e
	}
	return map[string]any{"path": path, "bytes": m.Windows.Bytes, "sha256": m.Windows.SHA256}, nil
}
func saveVerifiedWindowsRelease(path string, b []byte, artifact releaseFile) error {
	if e := verifyWindowsRelease(b, artifact); e != nil {
		return e
	}
	// Create exclusively only after full checksum and PE verification. Never
	// overwrite an existing file or automatically execute a downloaded binary.
	f, e := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0700)
	if e != nil {
		return errors.New("Não foi possível criar o arquivo sem sobrescrever.")
	}
	n, e := f.Write(b)
	if e == nil && n != len(b) {
		e = io.ErrShortWrite
	}
	if e == nil {
		e = f.Sync()
	}
	closeErr := f.Close()
	if e == nil {
		e = closeErr
	}
	if e != nil {
		os.Remove(path)
		return errors.New("Não foi possível salvar o arquivo.")
	}
	return nil
}
func verifyWindowsRelease(b []byte, f releaseFile) error {
	sum := sha256.Sum256(b)
	if int64(len(b)) != f.Bytes || hex.EncodeToString(sum[:]) != f.SHA256 {
		return errors.New("A atualização não corresponde ao SHA-256 publicado.")
	}
	p, e := pe.NewFile(bytes.NewReader(b))
	if e != nil {
		return errors.New("Executável Windows inválido.")
	}
	defer p.Close()
	if p.Machine != pe.IMAGE_FILE_MACHINE_AMD64 || p.Characteristics&0x0002 == 0 || p.Characteristics&0x2000 != 0 || p.OptionalHeader == nil {
		return errors.New("Executável Windows incompatível.")
	}
	return nil
}
func handlePublicStatus(w http.ResponseWriter, r *http.Request, canDownload bool) {
	if r.Method != http.MethodGet || r.Header.Get("X-Orbis-Local") != "1" {
		http.NotFound(w, r)
		return
	}
	jsonReply(w, publicUpdates.status(strings.TrimSpace(r.URL.Query().Get("refresh")) == "1", canDownload))
}
