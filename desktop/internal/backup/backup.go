// Package backup creates point-in-time, portable Orbis data snapshots.
// It never copies the host identity, certificate keys, access tokens or settings.
package backup

import (
	"archive/zip"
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
	"sort"
	"strings"
	"time"
	"unicode/utf8"
)

const maxCatalog = 32 * 1024 * 1024
const maxManifest = 64 * 1024 * 1024

var (
	idRE       = regexp.MustCompile(`^(?:[a-f0-9]{32}|[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12})$`)
	shaRE      = regexp.MustCompile(`^[a-f0-9]{64}$`)
	errChanged = errors.New("Os dados mudaram durante a cópia. Aguarde outras operações concluírem e tente novamente.")
	errCatalog = errors.New("Catálogo local inválido ou incompleto.")
)

// Result describes the newly committed archive. The archive is not encrypted;
// only the destination folder's access controls protect its contents.
type Result struct {
	Path      string `json:"path"`
	Bytes     int64  `json:"bytes"`
	SHA256    string `json:"sha256"`
	Files     int    `json:"files"`
	CreatedAt string `json:"createdAt"`
}

type entry struct {
	Path   string `json:"path"`
	Bytes  int64  `json:"bytes"`
	SHA256 string `json:"sha256"`
}
type manifest struct {
	Schema    int     `json:"schema"`
	CreatedAt string  `json:"createdAt"`
	Entries   []entry `json:"entries"`
}
type blob struct {
	ID     string `json:"id"`
	Bytes  int64  `json:"bytes"`
	SHA256 string `json:"sha256"`
}

func digest(b []byte) string {
	d := sha256.Sum256(b)
	return hex.EncodeToString(d[:])
}

func directory(path string) (string, error) {
	if !filepath.IsAbs(path) || strings.ContainsRune(path, 0) {
		return "", errors.New("Escolha o caminho absoluto de uma pasta existente.")
	}
	real, err := filepath.EvalSymlinks(filepath.Clean(path))
	if err != nil {
		return "", errors.New("Pasta indisponível. Verifique se ela existe e está acessível.")
	}
	st, err := os.Stat(real)
	if err != nil || !st.IsDir() {
		return "", errors.New("Escolha uma pasta existente.")
	}
	return real, nil
}

func inside(path, root string) bool {
	rel, err := filepath.Rel(root, path)
	return err == nil && (rel == "." || (rel != ".." && !strings.HasPrefix(rel, ".."+string(os.PathSeparator)) && !filepath.IsAbs(rel)))
}

func regular(path string) (*os.File, error) {
	st, err := os.Lstat(path)
	if err != nil {
		return nil, err
	}
	if !st.Mode().IsRegular() {
		return nil, errors.New("Arquivo não regular na área local.")
	}
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	opened, err := f.Stat()
	if err != nil || !os.SameFile(st, opened) || !opened.Mode().IsRegular() {
		f.Close()
		return nil, errChanged
	}
	return f, nil
}

func readCatalog(dataDir string) ([]byte, error) {
	f, err := regular(filepath.Join(dataDir, "index.json"))
	if err != nil {
		return nil, fmt.Errorf("Catálogo indisponível: %w", err)
	}
	defer f.Close()
	raw, err := io.ReadAll(io.LimitReader(f, maxCatalog+1))
	if err != nil {
		return nil, err
	}
	if len(raw) > maxCatalog {
		return nil, errCatalog
	}
	return raw, nil
}

type kanbanColumn struct {
	ID    string `json:"id"`
	Title string `json:"title"`
	Kind  string `json:"kind"`
}

// Keep the optional custom columns in the portable snapshot. Rebuild each
// object from an explicit allowlist rather than copying unrelated fields.
func sanitizeKanban(raw json.RawMessage) (json.RawMessage, error) {
	var items []map[string]json.RawMessage
	if !utf8.Valid(raw) || json.Unmarshal(raw, &items) != nil || len(items) < 3 || len(items) > 60 {
		return nil, errCatalog
	}
	seen := map[string]bool{}
	kinds := map[string]bool{}
	columns := make([]kanbanColumn, 0, len(items))
	for _, item := range items {
		var c kanbanColumn
		if len(item) != 3 || json.Unmarshal(item["id"], &c.ID) != nil || json.Unmarshal(item["title"], &c.Title) != nil || json.Unmarshal(item["kind"], &c.Kind) != nil {
			return nil, errCatalog
		}
		if !(idRE.MatchString(c.ID) || c.ID == "todo" || c.ID == "doing" || c.ID == "done") || seen[c.ID] || len(c.Title) < 1 || len(c.Title) > 160 || strings.TrimSpace(c.Title) == "" {
			return nil, errCatalog
		}
		for _, r := range c.Title {
			if r < 32 || r == 127 {
				return nil, errCatalog
			}
		}
		switch c.Kind {
		case "todo", "doing", "done":
		default:
			return nil, errCatalog
		}
		seen[c.ID] = true
		kinds[c.Kind] = true
		columns = append(columns, c)
	}
	if !kinds["todo"] || !kinds["doing"] || !kinds["done"] {
		return nil, errCatalog
	}
	return json.Marshal(columns)
}

type chatChannel struct {
	ID         string   `json:"id"`
	Title      string   `json:"title"`
	MemberIDs  []string `json:"memberIds"`
	Restricted bool     `json:"restricted"`
}

func safeText(s string, max int, required bool) bool {
	if !utf8.ValidString(s) || len(s) > max || (required && strings.TrimSpace(s) == "") {
		return false
	}
	for _, r := range s {
		if r < 32 || r == 127 {
			return false
		}
	}
	return true
}

// A portable archive preserves private room IDs and historical member record
// IDs, never the access tokens or hashes themselves. Therefore a restored
// restricted room stays owner-only until the owner grants new member access.
func sanitizeChats(raw json.RawMessage) (json.RawMessage, map[string]bool, error) {
	var items []map[string]json.RawMessage
	if !utf8.Valid(raw) || json.Unmarshal(raw, &items) != nil || len(items) < 1 || len(items) > 60 {
		return nil, nil, errCatalog
	}
	seen := map[string]bool{}
	channels := make([]chatChannel, 0, len(items))
	for _, item := range items {
		var c chatChannel
		if len(item) != 4 || json.Unmarshal(item["id"], &c.ID) != nil || json.Unmarshal(item["title"], &c.Title) != nil || json.Unmarshal(item["memberIds"], &c.MemberIDs) != nil || json.Unmarshal(item["restricted"], &c.Restricted) != nil {
			return nil, nil, errCatalog
		}
		if !(c.ID == "general" || idRE.MatchString(c.ID)) || seen[c.ID] || !safeText(c.Title, 160, true) || c.MemberIDs == nil || len(c.MemberIDs) > 1024 {
			return nil, nil, errCatalog
		}
		rawRestricted := bytes.TrimSpace(item["restricted"])
		if !(bytes.Equal(rawRestricted, []byte("true")) || bytes.Equal(rawRestricted, []byte("false"))) {
			return nil, nil, errCatalog
		}
		members := map[string]bool{}
		for _, id := range c.MemberIDs {
			if !idRE.MatchString(id) || members[id] {
				return nil, nil, errCatalog
			}
			members[id] = true
		}
		if c.ID == "general" {
			if c.Restricted || len(c.MemberIDs) != 0 {
				return nil, nil, errCatalog
			}
		} else if !c.Restricted {
			return nil, nil, errCatalog
		}
		seen[c.ID] = true
		channels = append(channels, c)
	}
	if !seen["general"] {
		return nil, nil, errCatalog
	}
	out, e := json.Marshal(channels)
	return out, seen, e
}

func validateChatBindings(raw json.RawMessage, channels map[string]bool) error {
	var rows []struct {
		ChannelID *string `json:"channelId"`
	}
	if json.Unmarshal(raw, &rows) != nil || rows == nil {
		return errCatalog
	}
	for _, row := range rows {
		// A missing legacy field belongs to the general chat.
		if row.ChannelID != nil && !channels[*row.ChannelID] {
			return errCatalog
		}
	}
	return nil
}

type workspaceBranding struct {
	Name       string `json:"name"`
	LogoFileID string `json:"logoFileId"`
}

// A company logo is visible to all workspace members, so its file must belong
// to the general chat, be active, and match the server's image restrictions.
// The blob is included and integrity-checked with all other originals.
func sanitizeBranding(raw, rawFiles json.RawMessage) (json.RawMessage, error) {
	var fields map[string]json.RawMessage
	var b workspaceBranding
	if !utf8.Valid(raw) || json.Unmarshal(raw, &fields) != nil || len(fields) != 2 ||
		!bytes.HasPrefix(bytes.TrimSpace(fields["name"]), []byte{'"'}) ||
		!bytes.HasPrefix(bytes.TrimSpace(fields["logoFileId"]), []byte{'"'}) ||
		json.Unmarshal(fields["name"], &b.Name) != nil || json.Unmarshal(fields["logoFileId"], &b.LogoFileID) != nil ||
		!safeText(b.Name, 160, false) {
		return nil, errCatalog
	}
	if b.LogoFileID != "" {
		if !idRE.MatchString(b.LogoFileID) {
			return nil, errCatalog
		}
		var files []struct {
			ID        string          `json:"id"`
			MIME      string          `json:"mime"`
			Bytes     int64           `json:"bytes"`
			ChannelID *string         `json:"channelId"`
			DeletedAt json.RawMessage `json:"deletedAt"`
		}
		if json.Unmarshal(rawFiles, &files) != nil || files == nil {
			return nil, errCatalog
		}
		found := false
		for _, f := range files {
			if f.ID != b.LogoFileID {
				continue
			}
			deleted := bytes.TrimSpace(f.DeletedAt)
			if (f.ChannelID != nil && *f.ChannelID != "general") ||
				(len(deleted) > 0 && !bytes.Equal(deleted, []byte("null")) && !bytes.Equal(deleted, []byte(`""`))) ||
				f.Bytes < 1 || f.Bytes > 2*1024*1024 {
				return nil, errCatalog
			}
			switch f.MIME {
			case "image/png", "image/jpeg", "image/webp":
			default:
				return nil, errCatalog
			}
			found = true
			break
		}
		if !found {
			return nil, errCatalog
		}
	}
	return json.Marshal(b)
}

// sanitize copies only the v1 data schema, explicitly rebuilding top-level data
// and per-space fields; sharing credentials, job data and transfers cannot leak.
func sanitize(raw []byte) ([]byte, []blob, error) {
	var db map[string]json.RawMessage
	if json.Unmarshal(raw, &db) != nil {
		return nil, nil, errCatalog
	}
	var schema int
	if json.Unmarshal(db["schema"], &schema) != nil || schema != 1 {
		return nil, nil, errCatalog
	}
	for _, k := range []string{"quotaBytes", "warningBytes"} {
		var n int64
		if json.Unmarshal(db[k], &n) != nil || n < 0 {
			return nil, nil, errCatalog
		}
	}
	var spaces []struct {
		ID string `json:"id"`
	}
	if json.Unmarshal(db["spaces"], &spaces) != nil || spaces == nil {
		return nil, nil, errCatalog
	}
	var states map[string]json.RawMessage
	if bytes.Equal(bytes.TrimSpace(db["states"]), []byte("[]")) {
		states = map[string]json.RawMessage{}
	} else if json.Unmarshal(db["states"], &states) != nil || states == nil {
		return nil, nil, errCatalog
	}
	if len(spaces) != len(states) {
		return nil, nil, errCatalog
	}
	known := map[string]bool{}
	for _, sp := range spaces {
		if !idRE.MatchString(sp.ID) || known[sp.ID] {
			return nil, nil, errCatalog
		}
		known[sp.ID] = true
		if _, ok := states[sp.ID]; !ok {
			return nil, nil, errCatalog
		}
	}
	var defaultSpace string
	if len(db["defaultSpaceId"]) > 0 {
		if json.Unmarshal(db["defaultSpaceId"], &defaultSpace) != nil || (defaultSpace != "" && !known[defaultSpace]) {
			return nil, nil, errCatalog
		}
	}
	var blobs []blob
	seen := map[string]bool{}
	cleanStates := make(map[string]map[string]json.RawMessage, len(states))
	allowed := []string{"revision", "space", "notes", "tasks", "events", "messages", "folders", "files", "boards", "boardItems", "aiMessages"}
	for sid, r := range states {
		if !known[sid] {
			return nil, nil, errCatalog
		}
		var state map[string]json.RawMessage
		if json.Unmarshal(r, &state) != nil {
			return nil, nil, errCatalog
		}
		var sp struct {
			ID string `json:"id"`
		}
		var rev int64
		if json.Unmarshal(state["space"], &sp) != nil || sp.ID != sid || json.Unmarshal(state["revision"], &rev) != nil || rev < 0 {
			return nil, nil, errCatalog
		}
		clean := make(map[string]json.RawMessage, len(allowed))
		for _, k := range allowed {
			value, ok := state[k]
			if !ok {
				return nil, nil, errCatalog
			}
			clean[k] = value
		}
		if rawColumns, ok := state["kanbanColumns"]; ok {
			columns, e := sanitizeKanban(rawColumns)
			if e != nil {
				return nil, nil, e
			}
			clean["kanbanColumns"] = columns
		}
		chatIDs := map[string]bool{"general": true}
		if rawChats, ok := state["chatChannels"]; ok {
			chats, ids, e := sanitizeChats(rawChats)
			if e != nil {
				return nil, nil, e
			}
			clean["chatChannels"] = chats
			chatIDs = ids
		}
		for _, k := range []string{"messages", "files"} {
			if e := validateChatBindings(clean[k], chatIDs); e != nil {
				return nil, nil, e
			}
		}
		if rawBranding, ok := state["branding"]; ok {
			branding, e := sanitizeBranding(rawBranding, clean["files"])
			if e != nil {
				return nil, nil, e
			}
			clean["branding"] = branding
		}
		var files []blob
		if json.Unmarshal(clean["files"], &files) != nil || files == nil {
			return nil, nil, errCatalog
		}
		for _, f := range files {
			if !idRE.MatchString(f.ID) || seen[f.ID] || f.Bytes < 0 || !shaRE.MatchString(f.SHA256) {
				return nil, nil, errCatalog
			}
			seen[f.ID] = true
			blobs = append(blobs, f)
		}
		cleanStates[sid] = clean
	}
	statesRaw, err := json.Marshal(cleanStates)
	if err != nil {
		return nil, nil, err
	}
	def, err := json.Marshal(defaultSpace)
	if err != nil {
		return nil, nil, err
	}
	clean := map[string]json.RawMessage{
		"schema": db["schema"], "quotaBytes": db["quotaBytes"], "warningBytes": db["warningBytes"],
		"spaces": db["spaces"], "states": statesRaw, "defaultSpaceId": def,
		"tokens": json.RawMessage("[]"), "jobs": json.RawMessage("[]"), "uploads": json.RawMessage("[]"),
	}
	if raw, ok := db["ownerProfile"]; ok {
		var profile struct {
			Name     string  `json:"name"`
			Avatar   string  `json:"avatar"`
			Position *string `json:"position,omitempty"`
			Company  *string `json:"company,omitempty"`
		}
		if !utf8.Valid(raw) || json.Unmarshal(raw, &profile) != nil || !safeText(profile.Name, 100, false) {
			return nil, nil, errCatalog
		}
		if (profile.Position != nil && !safeText(*profile.Position, 120, false)) || (profile.Company != nil && !safeText(*profile.Company, 160, false)) {
			return nil, nil, errCatalog
		}
		switch profile.Avatar {
		case "initials", "planet", "star", "moon", "leaf", "cat", "fox", "bird", "lightning", "flame", "wave", "gem", "sun":
		default:
			return nil, nil, errCatalog
		}
		encoded, e := json.Marshal(profile)
		if e != nil {
			return nil, nil, e
		}
		clean["ownerProfile"] = encoded
	}
	data, err := json.Marshal(clean)
	if err != nil {
		return nil, nil, err
	}
	if len(data) > maxCatalog {
		return nil, nil, errCatalog
	}
	sort.Slice(blobs, func(i, j int) bool { return blobs[i].ID < blobs[j].ID })
	return data, blobs, nil
}

func createEntry(z *zip.Writer, name string, now time.Time) (io.Writer, error) {
	header := &zip.FileHeader{Name: name, Method: zip.Deflate, Modified: now}
	header.SetMode(0600)
	return z.CreateHeader(header)
}

// Create backs up only committed records and originals (including trash). Call
// with the host's exclusive API guard held; a catalog digest check and blob hash
// check also reject changes, missing or corrupted files. The snapshot is saved
// under a unique final name only after full success. No live data is altered.
func Create(dataDir, destinationDir string) (result Result, err error) {
	dataDir, err = directory(dataDir)
	if err != nil {
		return result, err
	}
	destinationDir, err = directory(destinationDir)
	if err != nil {
		return result, err
	}
	if inside(destinationDir, dataDir) {
		return result, errors.New("A pasta de backup deve ficar fora dos dados ativos do Orbis.")
	}
	raw, err := readCatalog(dataDir)
	if err != nil {
		return result, err
	}
	catalog, blobs, err := sanitize(raw)
	if err != nil {
		return result, err
	}
	blobDir := filepath.Join(dataDir, "blobs")
	if len(blobs) > 0 {
		st, e := os.Lstat(blobDir)
		if e != nil || !st.IsDir() || st.Mode()&os.ModeSymlink != 0 {
			return result, errors.New("Originais indisponíveis.")
		}
	}
	tmp, err := os.CreateTemp(destinationDir, ".orbis-*.partial")
	if err != nil {
		return result, errors.New("Não foi possível criar o backup na pasta escolhida.")
	}
	tmpName := tmp.Name()
	defer func() {
		tmp.Close()
		if err != nil {
			os.Remove(tmpName)
		}
	}()
	archiveHash := sha256.New()
	z := zip.NewWriter(io.MultiWriter(tmp, archiveHash))
	closed := false
	defer func() {
		if !closed {
			z.Close()
		}
	}()
	now := time.Now().UTC()
	m := manifest{Schema: 1, CreatedAt: now.Format(time.RFC3339), Entries: []entry{{Path: "index.json", Bytes: int64(len(catalog)), SHA256: digest(catalog)}}}
	w, err := createEntry(z, "index.json", now)
	if err != nil {
		return result, err
	}
	if _, err = w.Write(catalog); err != nil {
		return result, err
	}
	for _, f := range blobs {
		name := "blobs/" + f.ID + ".blob"
		path := filepath.Join(blobDir, f.ID+".blob")
		src, e := regular(path)
		if e != nil {
			return result, errors.New("Um original está indisponível. Nenhum backup foi publicado.")
		}
		st, e := src.Stat()
		if e != nil || st.Size() != f.Bytes {
			src.Close()
			return result, errors.New("Um original tem tamanho diferente do catálogo.")
		}
		w, e := createEntry(z, name, now)
		if e != nil {
			src.Close()
			return result, e
		}
		h := sha256.New()
		n, e := io.Copy(io.MultiWriter(w, h), src)
		ce := src.Close()
		if e != nil {
			return result, e
		}
		if ce != nil {
			return result, ce
		}
		if n != f.Bytes || hex.EncodeToString(h.Sum(nil)) != f.SHA256 {
			return result, errors.New("Integridade de um original não confere.")
		}
		m.Entries = append(m.Entries, entry{Path: name, Bytes: f.Bytes, SHA256: f.SHA256})
	}
	again, err := readCatalog(dataDir)
	if err != nil {
		return result, err
	}
	if !bytes.Equal(raw, again) {
		return result, errChanged
	}
	meta, err := json.MarshalIndent(m, "", "  ")
	if err != nil {
		return result, err
	}
	w, err = createEntry(z, "manifest.json", now)
	if err != nil {
		return result, err
	}
	if _, err = w.Write(meta); err != nil {
		return result, err
	}
	err = z.Close()
	closed = true
	if err != nil {
		return result, err
	}
	if err = tmp.Sync(); err != nil {
		return result, err
	}
	st, err := tmp.Stat()
	if err != nil {
		return result, err
	}
	if err = tmp.Close(); err != nil {
		return result, err
	}
	var nonce [12]byte
	if _, err = rand.Read(nonce[:]); err != nil {
		return result, err
	}
	name := fmt.Sprintf("Orbis-backup-%s-%s.zip", now.Format("20060102-150405Z"), hex.EncodeToString(nonce[:]))
	final := filepath.Join(destinationDir, name)
	if _, e := os.Lstat(final); !os.IsNotExist(e) {
		return result, errors.New("Nome de backup indisponível. Tente novamente.")
	}
	if err = os.Rename(tmpName, final); err != nil {
		return result, err
	}
	return Result{Path: final, Bytes: st.Size(), SHA256: hex.EncodeToString(archiveHash.Sum(nil)), Files: len(blobs), CreatedAt: m.CreatedAt}, nil
}

func readZip(f *zip.File, limit int64) ([]byte, error) {
	if f == nil || f.UncompressedSize64 > uint64(limit) {
		return nil, errors.New("Entrada de backup inválida.")
	}
	r, e := f.Open()
	if e != nil {
		return nil, e
	}
	defer r.Close()
	b, e := io.ReadAll(io.LimitReader(r, limit+1))
	if e != nil {
		return nil, e
	}
	if int64(len(b)) > limit || uint64(len(b)) != f.UncompressedSize64 {
		return nil, errors.New("Entrada de backup truncada.")
	}
	return b, nil
}

// Verify checks exact manifest/catalog correspondence and every original's bytes
// without extracting or mutating anything. Unexpected, duplicate or unsafe ZIP
// paths and any non-data catalog entries are rejected.
func Verify(path string) error {
	z, e := zip.OpenReader(path)
	if e != nil {
		return e
	}
	defer z.Close()
	return verifyZip(z.File, nil)
}

func verifyZip(files []*zip.File, validated *manifest) error {
	entries := map[string]*zip.File{}
	for _, f := range files {
		name := f.Name
		if f.FileInfo().IsDir() || !f.Mode().IsRegular() || entries[name] != nil {
			return errors.New("Entradas de backup inválidas ou repetidas.")
		}
		if name != "index.json" && name != "manifest.json" {
			id := strings.TrimSuffix(strings.TrimPrefix(name, "blobs/"), ".blob")
			if !idRE.MatchString(id) || name != "blobs/"+id+".blob" {
				return errors.New("Caminho inesperado no backup.")
			}
		}
		entries[name] = f
	}
	catalog, e := readZip(entries["index.json"], maxCatalog)
	if e != nil {
		return e
	}
	clean, blobs, e := sanitize(catalog)
	if e != nil {
		return e
	}
	if !bytes.Equal(catalog, clean) {
		return errors.New("Catálogo do backup contém dados não portáteis.")
	}
	meta, e := readZip(entries["manifest.json"], maxManifest)
	if e != nil {
		return e
	}
	var m manifest
	if json.Unmarshal(meta, &m) != nil || m.Schema != 1 {
		return errors.New("Manifesto de backup inválido.")
	}
	if _, e = time.Parse(time.RFC3339, m.CreatedAt); e != nil {
		return errors.New("Data de backup inválida.")
	}
	if len(entries) != len(blobs)+2 || len(m.Entries) != len(blobs)+1 {
		return errors.New("Backup contém entradas ausentes ou adicionais.")
	}
	expected := map[string]entry{"index.json": {Path: "index.json", Bytes: int64(len(catalog)), SHA256: digest(catalog)}}
	for _, b := range blobs {
		name := "blobs/" + b.ID + ".blob"
		expected[name] = entry{Path: name, Bytes: b.Bytes, SHA256: b.SHA256}
	}
	for _, me := range m.Entries {
		ex, ok := expected[me.Path]
		if !ok || me != ex {
			return errors.New("Manifesto não corresponde ao catálogo.")
		}
		delete(expected, me.Path)
		f := entries[me.Path]
		if f == nil || f.UncompressedSize64 != uint64(me.Bytes) {
			return errors.New("Tamanho do conteúdo do backup não confere.")
		}
		r, e := f.Open()
		if e != nil {
			return e
		}
		h := sha256.New()
		n, e := io.Copy(h, r)
		r.Close()
		if e != nil {
			return e
		}
		if n != me.Bytes || hex.EncodeToString(h.Sum(nil)) != me.SHA256 {
			return errors.New("Integridade do conteúdo do backup não confere.")
		}
	}
	if len(expected) != 0 {
		return errors.New("Backup incompleto.")
	}
	if validated != nil {
		*validated = m
	}
	return nil
}

// ExtractVerified verifies a snapshot without trusting destination paths in the
// ZIP, then extracts only index.json and originals into an EXISTING EMPTY
// staging directory selected by the user. It never writes over an existing
// file or touches a live workspace. A failed extraction cleans up only files
// and directories created by this call. Host shutdown and any later manual
// swap of data directories are separate user actions.
func ExtractVerified(archive, destinationDir string) (err error) {
	if !filepath.IsAbs(archive) {
		return errors.New("Escolha o caminho absoluto do arquivo de backup.")
	}
	dest, err := directory(destinationDir)
	if err != nil {
		return err
	}
	items, err := os.ReadDir(dest)
	if err != nil || len(items) != 0 {
		return errors.New("Escolha uma pasta de restauração vazia e separada dos dados ativos.")
	}
	z, err := zip.OpenReader(archive)
	if err != nil {
		return err
	}
	defer z.Close()
	// Validate ZIP shape, catalog, manifest and all hashes first. Use the same
	// archive handle during extraction, checking each entry again as it is read.
	var m manifest
	if err = verifyZip(z.File, &m); err != nil {
		return err
	}
	files := make(map[string]*zip.File, len(z.File))
	for _, f := range z.File {
		files[f.Name] = f
	}
	items, err = os.ReadDir(dest)
	if err != nil || len(items) != 0 {
		return errors.New("A pasta de restauração deixou de estar vazia.")
	}
	var created []string
	defer func() {
		if err != nil {
			for n := len(created) - 1; n >= 0; n-- {
				os.Remove(created[n])
			}
		}
	}()
	blobDir := filepath.Join(dest, "blobs")
	// Create the directory without overwriting an existing entry, even if empty.
	if err = os.Mkdir(blobDir, 0700); err != nil {
		return err
	}
	created = append(created, blobDir)
	for _, me := range m.Entries {
		// Names have already been strictly validated. Check again rather than
		// accepting any path constructed from a modified manifest.
		name := me.Path
		if name != "index.json" {
			id := strings.TrimSuffix(strings.TrimPrefix(name, "blobs/"), ".blob")
			if !idRE.MatchString(id) || name != "blobs/"+id+".blob" {
				return errors.New("Caminho inesperado no backup.")
			}
		}
		dst := filepath.Join(dest, filepath.FromSlash(name))
		if !inside(dst, dest) {
			return errors.New("Caminho fora da pasta de restauração.")
		}
		f := files[name]
		if f == nil || me.Bytes < 0 || f.UncompressedSize64 != uint64(me.Bytes) || !shaRE.MatchString(me.SHA256) {
			return errors.New("Entrada de restauração inválida.")
		}
		r, e := f.Open()
		if e != nil {
			return e
		}
		out, e := os.OpenFile(dst, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0600)
		if e != nil {
			r.Close()
			return e
		}
		created = append(created, dst)
		h := sha256.New()
		n, e := io.Copy(io.MultiWriter(out, h), r)
		rc := r.Close()
		se := out.Sync()
		ce := out.Close()
		if e != nil {
			return e
		}
		if rc != nil {
			return rc
		}
		if se != nil {
			return se
		}
		if ce != nil {
			return ce
		}
		if n != me.Bytes || hex.EncodeToString(h.Sum(nil)) != me.SHA256 {
			return errors.New("Integridade divergente durante restauração.")
		}
	}
	return nil
}
