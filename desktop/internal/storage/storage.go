// Package storage selects an independent central data location for a single
// Orbis host. Clients must use that host's HTTPS API; they do not open the NAS.
package storage

import (
	"bytes"
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"sort"
	"strings"
	"sync/atomic"
	"time"
)

const (
	locationFile = "storage-location.json"
	ownerFile    = ".orbis-owner.json"
	hostLockFile = ".orbis-host.lock"
	maxCatalog   = 32 * 1024 * 1024
)

var (
	hex64          = regexp.MustCompile(`^[a-f0-9]{64}$`)
	hex32          = regexp.MustCompile(`^[a-f0-9]{32}$`)
	idRE           = regexp.MustCompile(`^(?:[a-f0-9]{32}|[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})$`)
	errUnavailable = errors.New("Armazenamento central indisponível ou alterado. Reconecte a pasta selecionada; o Orbis não usará uma pasta alternativa.")
	errInUse       = errors.New("Armazenamento central bloqueado por outra instância, ou rede indisponível. Encerre o outro host ou reconecte o NAS.")
	errHost        = errors.New("A pasta pertence a outro host Orbis. Use uma pasta nova e vazia.")
)

type binding struct {
	Schema    int    `json:"schema"`
	HostID    string `json:"hostId"`
	StorageID string `json:"storageId"`
}

type location struct {
	Schema    int    `json:"schema"`
	Path      string `json:"path"`
	HostID    string `json:"hostId"`
	StorageID string `json:"storageId"`
}

type Result struct {
	Path         string `json:"path"`
	PreviousPath string `json:"previousPath"`
	Bytes        int64  `json:"bytes"`
	Files        int    `json:"files"`
}

// Lease holds an OS-level exclusive file lock for as long as the data location
// is served by this process. Keep it open until the PHP process has exited.
type Lease struct {
	path       string
	owner      binding
	unlock     func() error
	hadCatalog atomic.Bool
}

func (l *Lease) Close() error {
	if l == nil || l.unlock == nil {
		return nil
	}
	f := l.unlock
	l.unlock = nil
	return f()
}

// Check verifies the marker on the live data path. Call before forwarding an
// API operation. The random storage ID catches disconnection/reassignment of an
// SMB drive letter or replaced directory; never bootstrap an empty replacement.
func (l *Lease) Check() error {
	if l == nil || l.unlock == nil {
		return errUnavailable
	}
	real, e := directory(l.path)
	if e != nil || !samePath(real, l.path) {
		return errUnavailable
	}
	b, e := readBinding(real)
	if e != nil || b != l.owner {
		return errUnavailable
	}
	if st, e := os.Lstat(filepath.Join(real, "index.json")); e == nil && st.Mode().IsRegular() {
		l.hadCatalog.Store(true)
	} else if l.hadCatalog.Load() || !os.IsNotExist(e) {
		return errUnavailable
	}
	return nil
}

func digest(b []byte) string {
	h := sha256.Sum256(b)
	return hex.EncodeToString(h[:])
}

func randomID() (string, error) {
	var nonce [16]byte
	if _, e := rand.Read(nonce[:]); e != nil {
		return "", e
	}
	return hex.EncodeToString(nonce[:]), nil
}

func directory(path string) (string, error) {
	if !filepath.IsAbs(path) || strings.ContainsRune(path, 0) {
		return "", errors.New("Escolha uma pasta existente com caminho absoluto.")
	}
	real, e := filepath.EvalSymlinks(filepath.Clean(path))
	if e != nil {
		return "", errors.New("Pasta indisponível. Verifique a conexão e as permissões do NAS.")
	}
	st, e := os.Stat(real)
	if e != nil || !st.IsDir() {
		return "", errors.New("Escolha uma pasta existente.")
	}
	return filepath.Clean(real), nil
}

func samePath(a, b string) bool {
	a = filepath.Clean(a)
	b = filepath.Clean(b)
	if runtime.GOOS == "windows" {
		return strings.EqualFold(a, b)
	}
	return a == b
}

// containsDir checks canonical ancestors and same-file identity to catch mapped
// drive versus UNC aliases. It never writes anything to either path.
func containsDir(path, root string) bool {
	rel, e := filepath.Rel(root, path)
	if e == nil && (rel == "." || (rel != ".." && !strings.HasPrefix(rel, ".."+string(os.PathSeparator)) && !filepath.IsAbs(rel))) {
		return true
	}
	rs, e := os.Stat(root)
	if e != nil {
		return false
	}
	for {
		if st, e := os.Stat(path); e == nil && os.SameFile(st, rs) {
			return true
		}
		next := filepath.Dir(path)
		if samePath(next, path) {
			return false
		}
		path = next
	}
}

func openRegular(path string) (*os.File, error) {
	st, e := os.Lstat(path)
	if e != nil {
		return nil, e
	}
	if !st.Mode().IsRegular() {
		return nil, errors.New("Arquivo de dados inválido.")
	}
	f, e := os.Open(path)
	if e != nil {
		return nil, e
	}
	got, e := f.Stat()
	if e != nil || !got.Mode().IsRegular() || !os.SameFile(st, got) {
		f.Close()
		return nil, errors.New("Arquivo de dados mudou.")
	}
	return f, nil
}

func readRegular(path string, max int64) ([]byte, error) {
	f, e := openRegular(path)
	if e != nil {
		return nil, e
	}
	defer f.Close()
	raw, e := io.ReadAll(io.LimitReader(f, max+1))
	if e != nil {
		return nil, e
	}
	if int64(len(raw)) > max {
		return nil, errors.New("Arquivo de dados excede o limite.")
	}
	return raw, nil
}

func decodeStrict(raw []byte, dest any) error {
	d := json.NewDecoder(bytes.NewReader(raw))
	d.DisallowUnknownFields()
	if e := d.Decode(dest); e != nil {
		return e
	}
	var extra any
	if e := d.Decode(&extra); e != io.EOF {
		return errors.New("Dados JSON adicionais ou inválidos.")
	}
	return nil
}

func readBinding(path string) (b binding, e error) {
	raw, e := readRegular(filepath.Join(path, ownerFile), 4096)
	if e != nil {
		return b, e
	}
	if e = decodeStrict(raw, &b); e != nil {
		return b, e
	}
	if b.Schema != 1 || !hex64.MatchString(b.HostID) || !hex32.MatchString(b.StorageID) {
		return b, errUnavailable
	}
	return b, nil
}

func writeExclusive(path string, raw []byte) (err error) {
	f, e := os.OpenFile(path, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if e != nil {
		return e
	}
	defer func() {
		f.Close()
		if err != nil {
			os.Remove(path)
		}
	}()
	if n, e := f.Write(raw); e != nil {
		return e
	} else if n != len(raw) {
		return io.ErrShortWrite
	}
	if e = f.Sync(); e != nil {
		return e
	}
	return f.Close()
}

func newBinding(path, hostID string) (b binding, e error) {
	if !hex64.MatchString(hostID) {
		return b, errors.New("Identidade do host inválida.")
	}
	id, e := randomID()
	if e != nil {
		return b, e
	}
	b = binding{Schema: 1, HostID: hostID, StorageID: id}
	raw, e := json.Marshal(b)
	if e != nil {
		return b, e
	}
	if e = writeExclusive(filepath.Join(path, ownerFile), raw); e != nil {
		return b, e
	}
	return b, nil
}

// Load defaults to profile/data only if no explicit location is configured.
// Once configured, any absence, marker mismatch or network failure is fatal.
func Load(profileDir, hostID string) (string, error) {
	if !hex64.MatchString(hostID) || !filepath.IsAbs(profileDir) {
		return "", errors.New("Identidade ou perfil do host inválido.")
	}
	raw, e := readRegular(filepath.Join(profileDir, locationFile), 16384)
	if os.IsNotExist(e) {
		data := filepath.Join(profileDir, "data")
		if e := os.MkdirAll(data, 0700); e != nil {
			return "", e
		}
		if st, e := os.Lstat(data); e != nil || !st.IsDir() || st.Mode()&os.ModeSymlink != 0 {
			return "", errors.New("Pasta local do perfil inválida.")
		}
		return directory(data)
	}
	if e != nil {
		return "", errUnavailable
	}
	var loc location
	if decodeStrict(raw, &loc) != nil || loc.Schema != 1 || loc.HostID != hostID || !hex32.MatchString(loc.StorageID) {
		return "", errUnavailable
	}
	real, e := directory(loc.Path)
	if e != nil || !samePath(real, loc.Path) {
		return "", errUnavailable
	}
	b, e := readBinding(real)
	if e != nil || b.HostID != hostID || b.StorageID != loc.StorageID {
		return "", errUnavailable
	}
	if st, e := os.Lstat(filepath.Join(real, "index.json")); e != nil || !st.Mode().IsRegular() {
		return "", errUnavailable
	}
	return real, nil
}

// Acquire refuses a directory bound to another host and takes the exclusive
// lifetime lock. A legacy/default local data directory gets a new marker on
// first launch. For selected central data use Load first (which requires an
// existing marker/id and never creates one).
func Acquire(dataDir, hostID string) (*Lease, error) {
	if !hex64.MatchString(hostID) {
		return nil, errors.New("Identidade do host inválida.")
	}
	real, e := directory(dataDir)
	if e != nil {
		return nil, e
	}
	unlock, e := lockHost(filepath.Join(real, hostLockFile))
	if e != nil {
		return nil, errInUse
	}
	ok := false
	defer func() {
		if !ok {
			unlock()
		}
	}()
	b, e := readBinding(real)
	if os.IsNotExist(e) {
		// O_EXCL prevents overwriting any other marker; controlled by lease.
		b, e = newBinding(real, hostID)
	}
	if e != nil {
		return nil, errUnavailable
	}
	if b.HostID != hostID {
		return nil, errHost
	}
	l := &Lease{path: real, owner: b, unlock: unlock}
	if e = l.Check(); e != nil {
		return nil, e
	}
	ok = true
	return l, nil
}

type blob struct {
	ID     string `json:"id"`
	Bytes  int64  `json:"bytes"`
	SHA256 string `json:"sha256"`
}

// committed parses only the minimum structure necessary to validate originals.
// The catalog itself is copied byte-for-byte: this is a migration, not a backup
// export. All team roles, tokens, assignments, jobs and profile IDs survive.
func committed(raw []byte) ([]blob, error) {
	var db struct {
		Schema int `json:"schema"`
		Spaces []struct {
			ID string `json:"id"`
		} `json:"spaces"`
		States  json.RawMessage `json:"states"`
		Uploads []struct {
			Status string `json:"status"`
		} `json:"uploads"`
	}
	if json.Unmarshal(raw, &db) != nil || db.Schema != 1 || db.Spaces == nil || db.Uploads == nil {
		return nil, errors.New("Catálogo inválido.")
	}
	for _, u := range db.Uploads {
		if u.Status != "done" {
			return nil, errors.New("Ainda há transferências em curso ou incompletas. Conclua ou cancele todos os envios antes de mudar a pasta de armazenamento.")
		}
	}
	var states map[string]struct {
		Space struct {
			ID string `json:"id"`
		} `json:"space"`
		Files []blob `json:"files"`
	}
	if bytes.Equal(bytes.TrimSpace(db.States), []byte("[]")) {
		states = map[string]struct {
			Space struct {
				ID string `json:"id"`
			} `json:"space"`
			Files []blob `json:"files"`
		}{}
	} else if json.Unmarshal(db.States, &states) != nil || states == nil {
		return nil, errors.New("Catálogo inválido.")
	}
	if len(states) != len(db.Spaces) {
		return nil, errors.New("Catálogo inválido.")
	}
	seenSpace := map[string]bool{}
	seenFile := map[string]bool{}
	var files []blob
	for _, s := range db.Spaces {
		if !idRE.MatchString(s.ID) || seenSpace[s.ID] {
			return nil, errors.New("Catálogo inválido.")
		}
		seenSpace[s.ID] = true
		st, ok := states[s.ID]
		if !ok || st.Space.ID != s.ID || st.Files == nil {
			return nil, errors.New("Catálogo inválido.")
		}
		for _, f := range st.Files {
			if !idRE.MatchString(f.ID) || seenFile[f.ID] || f.Bytes < 0 || !hex64.MatchString(f.SHA256) {
				return nil, errors.New("Metadados de arquivo inválidos.")
			}
			seenFile[f.ID] = true
			files = append(files, f)
		}
	}
	sort.Slice(files, func(i, j int) bool { return files[i].ID < files[j].ID })
	return files, nil
}

func copyBlob(src, dst string, meta blob) (err error) {
	f, e := openRegular(src)
	if e != nil {
		return errors.New("Original indisponível. A migração foi cancelada.")
	}
	defer f.Close()
	st, e := f.Stat()
	if e != nil || st.Size() != meta.Bytes {
		return errors.New("Tamanho de original divergente.")
	}
	out, e := os.OpenFile(dst, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
	if e != nil {
		return e
	}
	defer func() {
		out.Close()
		if err != nil {
			os.Remove(dst)
		}
	}()
	h := sha256.New()
	n, e := io.Copy(io.MultiWriter(out, h), f)
	if e != nil {
		return e
	}
	if n != meta.Bytes || hex.EncodeToString(h.Sum(nil)) != meta.SHA256 {
		return errors.New("Integridade de original divergente.")
	}
	if e = out.Sync(); e != nil {
		return e
	}
	if e = out.Close(); e != nil {
		return e
	}
	// Reread destination to ensure the filesystem wrote the actual bytes.
	check, e := openRegular(dst)
	if e != nil {
		return e
	}
	defer check.Close()
	h.Reset()
	n, e = io.Copy(h, check)
	if e != nil {
		return e
	}
	if n != meta.Bytes || hex.EncodeToString(h.Sum(nil)) != meta.SHA256 {
		return errors.New("Integridade da cópia no destino divergente.")
	}
	return nil
}

func saveLocation(profile string, loc location) (err error) {
	path := filepath.Join(profile, locationFile)
	if st, e := os.Lstat(path); e == nil && !st.Mode().IsRegular() {
		return errors.New("Configuração de armazenamento inválida.")
	} else if e != nil && !os.IsNotExist(e) {
		return e
	}
	raw, e := json.Marshal(loc)
	if e != nil {
		return e
	}
	f, e := os.CreateTemp(profile, ".storage-location-*")
	if e != nil {
		return e
	}
	name := f.Name()
	defer func() { f.Close(); os.Remove(name) }()
	if n, e := f.Write(raw); e != nil {
		return e
	} else if n != len(raw) {
		return io.ErrShortWrite
	}
	if e = f.Sync(); e != nil {
		return e
	}
	if e = f.Close(); e != nil {
		return e
	}
	if e = os.Rename(name, path); e != nil {
		return e
	}
	return nil
}

// Select migrates a point-in-time copy of the live catalog and every committed
// original to a new independent child inside a selected empty directory.
// The caller MUST hold the exclusive API gate, then keep it closed and shut
// down PHP immediately on success. The new selection takes effect next start.
// We never move/delete source data or overwrite an existing destination.
func Select(profileDir, currentDataDir, selectedFolder, hostID string) (res Result, err error) {
	if !hex64.MatchString(hostID) {
		return res, errors.New("Identidade do host inválida.")
	}
	profile, e := directory(profileDir)
	if e != nil {
		return res, e
	}
	source, e := directory(currentDataDir)
	if e != nil {
		return res, e
	}
	destination, e := directory(selectedFolder)
	if e != nil {
		return res, e
	}
	if containsDir(destination, profile) || containsDir(destination, source) {
		return res, errors.New("Escolha uma pasta privada fora do perfil e do armazenamento atual.")
	}
	l, e := Load(profile, hostID)
	if e != nil {
		return res, e
	}
	current, e := directory(l)
	if e != nil || !samePath(current, source) {
		return res, errUnavailable
	}
	b, e := readBinding(source)
	if e != nil || b.HostID != hostID {
		return res, errUnavailable
	}
	items, e := os.ReadDir(destination)
	if e != nil || len(items) != 0 {
		return res, errors.New("Escolha ou crie uma pasta vazia no NAS ou em outro disco.")
	}
	raw, e := readRegular(filepath.Join(source, "index.json"), maxCatalog)
	if e != nil {
		return res, errors.New("Catálogo local indisponível.")
	}
	blobs, e := committed(raw)
	if e != nil {
		return res, e
	}
	blobSource := filepath.Join(source, "blobs")
	if len(blobs) > 0 {
		st, e := os.Lstat(blobSource)
		if e != nil || !st.IsDir() || st.Mode()&os.ModeSymlink != 0 {
			return res, errors.New("Pasta de originais indisponível.")
		}
	}
	stage, e := os.MkdirTemp(destination, ".orbis-migrating-*")
	if e != nil {
		return res, e
	}
	committed := false
	defer func() {
		if !committed {
			os.RemoveAll(stage)
		}
	}()
	for _, name := range []string{"blobs", "uploads", "tmp"} {
		if e = os.Mkdir(filepath.Join(stage, name), 0700); e != nil {
			return res, e
		}
	}
	total := int64(len(raw))
	for _, f := range blobs {
		name := f.ID + ".blob"
		if e = copyBlob(filepath.Join(blobSource, name), filepath.Join(stage, "blobs", name), f); e != nil {
			return res, e
		}
		total += f.Bytes
	}
	// Copy catalog bytes unchanged and validate on the destination filesystem.
	if e = writeExclusive(filepath.Join(stage, "index.json"), raw); e != nil {
		return res, e
	}
	again, e := readRegular(filepath.Join(stage, "index.json"), maxCatalog)
	if e != nil || !bytes.Equal(raw, again) {
		return res, errors.New("Catálogo no destino diverge da origem.")
	}
	// Verify the source stayed consistent throughout the copy.
	again, e = readRegular(filepath.Join(source, "index.json"), maxCatalog)
	if e != nil || !bytes.Equal(raw, again) {
		return res, errors.New("O catálogo foi alterado durante a migração. Tente novamente.")
	}
	if live, e := readBinding(source); e != nil || live != b {
		return res, errUnavailable
	}
	// Probe file replacement (the same pattern PHP uses for atomic updates)
	// on the destination filesystem. Nothing live is touched.
	probe := filepath.Join(stage, ".probe-original")
	probeNext := filepath.Join(stage, ".probe-new")
	if e = writeExclusive(probe, []byte("orbis")); e != nil {
		return res, e
	}
	if e = writeExclusive(probeNext, []byte("orbis-replace")); e != nil {
		return res, e
	}
	if e = os.Rename(probeNext, probe); e != nil {
		return res, errors.New("O destino não permite atualização atômica de arquivos.")
	}
	got, e := readRegular(probe, 64)
	if e != nil || string(got) != "orbis-replace" {
		return res, errors.New("O destino não confirmou atualização de arquivo.")
	}
	if e = os.Remove(probe); e != nil {
		return res, e
	}
	newOwner, e := newBinding(stage, hostID)
	if e != nil {
		return res, e
	}
	// Check that the destination implements the lifetime-lock primitive.
	lease, e := Acquire(stage, hostID)
	if e != nil {
		return res, e
	}
	second, e := Acquire(stage, hostID)
	if e == nil {
		second.Close()
		lease.Close()
		return res, errors.New("O destino não garante bloqueio exclusivo.")
	}
	if e = lease.Check(); e != nil {
		lease.Close()
		return res, e
	}
	if e = lease.Close(); e != nil {
		return res, e
	}
	nonce, e := randomID()
	if e != nil {
		return res, e
	}
	final := filepath.Join(destination, "OrbisData-"+time.Now().UTC().Format("20060102-150405Z")+"-"+nonce)
	if _, e = os.Lstat(final); !os.IsNotExist(e) {
		return res, errors.New("Nome de destino indisponível.")
	}
	if e = os.Rename(stage, final); e != nil {
		return res, e
	}
	// Once published the complete data folder is never automatically deleted,
	// even if saving the local pointer fails. It can be recovered manually.
	committed = true
	real, e := directory(final)
	if e != nil {
		return res, fmt.Errorf("Cópia concluída, mas destino não pôde ser validado. A origem continua ativa.")
	}
	if e = saveLocation(profile, location{Schema: 1, Path: real, HostID: hostID, StorageID: newOwner.StorageID}); e != nil {
		return res, fmt.Errorf("Cópia verificada em %s; não foi possível salvar a seleção. A origem continua ativa: %w", real, e)
	}
	return Result{Path: real, PreviousPath: source, Bytes: total, Files: len(blobs)}, nil
}
