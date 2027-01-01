package main

import (
	"archive/zip"
	"bytes"
	"context"
	"crypto/sha256"
	"crypto/tls"
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"syscall"
	"time"
)

// This catalog is part of the signed software. Neither the web page nor the
// network can supply a URL, an expected digest or an installation path.
//
//go:embed clyde.models/assets/catalog.json
var catalogData []byte

const packURL = "https://raw.githubusercontent.com/HelloClyde/plaidbox-apps/main/models/clyde.models/v1/"
const maxPack = 32 << 20

type pack struct {
	ID, Hash string
	Size     int64
}

func catalogEntries() (map[string]pack, error) {
	var list []pack
	if err := json.Unmarshal(catalogData, &list); err != nil {
		return nil, err
	}
	ids := regexp.MustCompile("^[a-z][a-z0-9]{1,16}$")
	sums := regexp.MustCompile("^[a-f0-9]{64}$")
	packs := make(map[string]pack)
	for _, p := range list {
		if !ids.MatchString(p.ID) || !sums.MatchString(p.Hash) || p.Size < 1 || p.Size > maxPack || packs[p.ID].ID != "" {
			return nil, errors.New("invalid pack catalog")
		}
		packs[p.ID] = p
	}
	return packs, nil
}

func privateDir(dir string, create bool) error {
	for _, name := range []string{filepath.Dir(dir), dir} {
		if create {
			if err := os.Mkdir(name, 0700); err != nil && !os.IsExist(err) {
				return err
			}
		}
		info, err := os.Lstat(name)
		if err != nil {
			return err
		}
		if !info.IsDir() {
			return errors.New("invalid cache directory")
		}
	}
	return nil
}

func (p pack) file(dir string) string { return filepath.Join(dir, p.ID+".zip") }
func (p pack) verified(dir string) ([]byte, error) {
	name := p.file(dir)
	st, err := os.Lstat(name)
	if err != nil {
		return nil, err
	}
	if !st.Mode().IsRegular() || st.Size() != p.Size {
		return nil, errors.New("pack size mismatch")
	}
	f, err := os.OpenFile(name, os.O_RDONLY|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	current, err := f.Stat()
	if err != nil || !os.SameFile(st, current) {
		return nil, errors.New("file changed during verification")
	}
	data := make([]byte, p.Size)
	if _, err = io.ReadFull(f, data); err != nil {
		return nil, err
	}
	var extra [1]byte
	if n, e := f.Read(extra[:]); n != 0 || e != io.EOF || fmt.Sprintf("%x", sha256.Sum256(data)) != p.Hash {
		return nil, errors.New("pack digest mismatch")
	}
	return data, nil
}

// Verification stamps in /run only save polling work. The apply path always
// checks the exact bytes it stages, even if the display stamp matches.
func (p pack) displayed(dir string) (exists, valid bool) {
	st, err := os.Lstat(p.file(dir))
	if err != nil {
		return false, false
	}
	if !st.Mode().IsRegular() || st.Size() != p.Size {
		return true, false
	}
	s := st.Sys().(*syscall.Stat_t)
	stamp := fmt.Sprintf("%s:%d:%d:%v:%v", p.Hash, s.Dev, s.Ino, s.Mtim, s.Ctim)
	key := ".verified-" + p.ID
	if b, err := os.ReadFile(key); err == nil {
		if string(b) == stamp {
			return true, true
		}
		if string(b) == "!"+stamp {
			return true, false
		}
	}
	_, err = p.verified(dir)
	if err != nil {
		stamp = "!" + stamp
	}
	_ = publish(key, []byte(stamp), 0600)
	return true, err == nil
}

func cacheStatus(dir string, packs map[string]pack, selected string) {
	cached, broken := []string{}, []string{}
	var received int64
	status := map[string]any{}
	if err := privateDir(dir, false); err == nil {
		for id, p := range packs {
			exists, valid := p.displayed(dir)
			if valid {
				cached = append(cached, id)
			} else if exists {
				broken = append(broken, id)
			}
			if id == selected {
				if st, err := os.Lstat(p.file(dir) + ".part"); err == nil && st.Mode().IsRegular() {
					received = st.Size()
				}
			}
		}
	} else if !os.IsNotExist(err) {
		status["error"] = "STORAGE"
	}
	status["cached"], status["broken"], status["received"] = cached, broken, received
	_ = json.NewEncoder(os.Stdout).Encode(status)
}

func newClient() *http.Client {
	return &http.Client{
		Transport: &http.Transport{
			DialContext:           (&net.Dialer{Timeout: 10 * time.Second}).DialContext,
			TLSClientConfig:       &tls.Config{MinVersion: tls.VersionTLS12},
			TLSHandshakeTimeout:   10 * time.Second,
			ResponseHeaderTimeout: 18 * time.Second,
			DisableCompression:    true,
			DisableKeepAlives:     true,
		},
		Timeout:       90 * time.Second,
		CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse },
	}
}

func (p pack) fetch(ctx context.Context, client *http.Client, dir string) (string, error) {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, packURL+p.ID+".zip", nil)
	if err != nil {
		return "NETWORK", err
	}
	req.Header.Set("Accept-Encoding", "identity")
	resp, err := client.Do(req)
	if err != nil {
		return "NETWORK", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		err = fmt.Errorf("HTTP %d", resp.StatusCode)
		if resp.StatusCode >= 500 || resp.StatusCode == 408 || resp.StatusCode == 429 {
			return "NETWORK", err
		}
		return "UNAVAILABLE", err
	}
	if resp.ContentLength >= 0 && resp.ContentLength != p.Size {
		return "INVALID", errors.New("unexpected response size")
	}
	end := p.file(dir)
	temp := end + ".part"
	f, err := os.OpenFile(temp, os.O_CREATE|os.O_WRONLY|os.O_EXCL, 0600)
	if err != nil {
		return "STORAGE", err
	}
	defer os.Remove(temp)
	defer f.Close()
	h := sha256.New()
	n, err := io.Copy(io.MultiWriter(f, h), io.LimitReader(resp.Body, p.Size+1))
	if err != nil {
		var problem *os.PathError
		if errors.As(err, &problem) {
			return "STORAGE", err
		}
		return "NETWORK", err
	}
	if n != p.Size || fmt.Sprintf("%x", h.Sum(nil)) != p.Hash {
		return "INVALID", errors.New("download failed length or SHA-256 check")
	}
	if err = f.Sync(); err != nil {
		return "STORAGE", err
	}
	if err = f.Close(); err != nil {
		return "STORAGE", err
	}
	if err = ctx.Err(); err != nil {
		return "CANCELLED", err
	}
	if err = os.Rename(temp, end); err != nil {
		return "STORAGE", err
	}
	return "READY", nil
}

func (p pack) download(ctx context.Context, client *http.Client, dir string) (string, error) {
	if err := privateDir(dir, true); err != nil {
		return "STORAGE", err
	}
	temp := p.file(dir) + ".part"
	if err := os.Remove(temp); err != nil && !os.IsNotExist(err) {
		return "STORAGE", err
	}
	if _, err := p.verified(dir); err == nil {
		return "READY", nil
	}
	var fs syscall.Statfs_t
	if err := syscall.Statfs(dir, &fs); err != nil {
		return "STORAGE", err
	}
	if fs.Bavail*uint64(fs.Bsize) < uint64(p.Size)+(8<<20) {
		return "SPACE", errors.New("insufficient space")
	}
	for attempt := 0; ; attempt++ {
		code, err := p.fetch(ctx, client, dir)
		if err == nil {
			return code, nil
		}
		if ctx.Err() != nil {
			return "CANCELLED", ctx.Err()
		}
		if code != "NETWORK" || attempt >= 1 {
			return code, err
		}
		select {
		case <-ctx.Done():
			return "CANCELLED", ctx.Err()
		case <-time.After(1200 * time.Millisecond):
		}
	}
}

func publish(name string, data []byte, mode os.FileMode) error {
	f, err := os.CreateTemp(filepath.Dir(name), ".pending-")
	if err != nil {
		return err
	}
	defer os.Remove(f.Name())
	defer f.Close()
	if _, err = f.Write(data); err != nil {
		return err
	}
	if err = f.Chmod(mode); err != nil {
		return err
	}
	if err = f.Close(); err != nil {
		return err
	}
	return os.Rename(f.Name(), name)
}

func (p pack) stage(dir string) error {
	if err := privateDir(dir, false); err != nil {
		return err
	}
	data, err := p.verified(dir)
	if err != nil {
		return err
	}
	if p.ID != "roadster" {
		return publish("addon.zip", data, 0600)
	}
	z, err := zip.NewReader(bytes.NewReader(data), int64(len(data)))
	if err != nil {
		return err
	}
	const patch = "pakchunk99-Linux_P.pak"
	want := map[string]struct {
		name string
		size uint64
	}{
		"RoadsterEgo.pak": {"roadster.pak", 24991948},
		patch:             {"paks/" + patch, 3029},
	}
	if len(z.File) != len(want) {
		return errors.New("unexpected Roadster file count")
	}
	for _, entry := range z.File {
		dest, ok := want[entry.Name]
		if !ok || !entry.Mode().IsRegular() || entry.UncompressedSize64 != dest.size {
			return errors.New("unexpected Roadster entry")
		}
		delete(want, entry.Name)
		r, e := entry.Open()
		if e != nil {
			return e
		}
		body, e := io.ReadAll(io.LimitReader(r, int64(dest.size)+1))
		r.Close()
		if e != nil || uint64(len(body)) != dest.size {
			return errors.New("damaged Roadster data")
		}
		if e = publish(dest.name, body, 0600); e != nil {
			return e
		}
	}
	return nil
}

func (p pack) remove(dir string) error {
	if err := privateDir(dir, false); err != nil {
		if os.IsNotExist(err) {
			return nil
		}
		return err
	}
	for _, name := range []string{p.file(dir) + ".part", p.file(dir)} {
		if st, err := os.Lstat(name); err == nil && st.IsDir() {
			return errors.New("refusing to remove directory")
		}
		if err := os.Remove(name); err != nil && !os.IsNotExist(err) {
			return err
		}
	}
	return nil
}

func cancelWatch(ctx context.Context, cancel context.CancelFunc) {
	ticker := time.NewTicker(200 * time.Millisecond)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if _, err := os.Lstat("transfer.cancel"); err == nil {
				cancel()
				return
			}
		}
	}
}

func cacheCommand(args []string) int {
	if len(args) != 3 {
		return 64
	}
	op, dir, id := args[0], args[1], args[2]
	packs, err := catalogEntries()
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		return 1
	}
	if op == "status" {
		cacheStatus(dir, packs, id)
		return 0
	}
	p, ok := packs[id]
	if !ok {
		return 64
	}
	code := ""
	switch op {
	case "get":
		ctx, cancel := context.WithCancel(context.Background())
		defer cancel()
		go cancelWatch(ctx, cancel)
		code, err = p.download(ctx, newClient(), dir)
	case "remove":
		err = p.remove(dir)
		code = "REMOVED"
		if err != nil {
			code = "STORAGE"
		}
	case "stage":
		err = p.stage(dir)
	default:
		return 64
	}
	if code != "" {
		fmt.Println(code)
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, op, id, err)
		return 1
	}
	return 0
}
