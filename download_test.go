package main

import (
	"context"
	"crypto/sha256"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

type transportFunc func(*http.Request) (*http.Response, error)

func (r transportFunc) RoundTrip(req *http.Request) (*http.Response, error) { return r(req) }

func localPacks(t *testing.T, h http.HandlerFunc) *http.Client {
	t.Helper()
	server := httptest.NewTLSServer(h)
	t.Cleanup(server.Close)
	target, err := url.Parse(server.URL)
	if err != nil {
		t.Fatal(err)
	}
	client := newClient()
	client.Transport = transportFunc(func(req *http.Request) (*http.Response, error) {
		if req.URL.String() != packURL+"test.zip" || req.Header.Get("Accept-Encoding") != "identity" {
			t.Errorf("unexpected request %v", req.URL)
		}
		copy := req.Clone(req.Context())
		copy.URL.Scheme = target.Scheme
		copy.URL.Host = target.Host
		return server.Client().Transport.RoundTrip(copy)
	})
	return client
}

func sample(t *testing.T) (pack, string, string) {
	t.Helper()
	data := strings.Repeat("data", 4000)
	return pack{ID: "test", Size: int64(len(data)), Hash: fmt.Sprintf("%x", sha256.Sum256([]byte(data)))}, filepath.Join(t.TempDir(), "app", "models"), data
}

func TestPackCatalog(t *testing.T) {
	list, err := catalogEntries()
	if err != nil || len(list) != 16 {
		t.Fatal(err, len(list))
	}
	for _, v := range []string{"../su27", "su27.zip", "download", "Godot", "roadster:gt", ""} {
		if _, ok := list[v]; ok {
			t.Error("unknown ID accepted", v)
		}
	}
	if cacheCommand([]string{"get", t.TempDir(), "../su27"}) != 64 {
		t.Fatal("path not rejected")
	}
}

func TestDownloadAndReuse(t *testing.T) {
	t.Chdir(t.TempDir())
	p, dir, data := sample(t)
	count := 0
	c := localPacks(t, func(w http.ResponseWriter, r *http.Request) {
		count++
		if count == 1 {
			w.WriteHeader(503)
			return
		}
		io.WriteString(w, data)
	})
	for i := 0; i < 2; i++ {
		if i == 1 {
			if e := os.WriteFile(p.file(dir)+".part", []byte("incomplete"), 0600); e != nil {
				t.Fatal(e)
			}
		}
		if got, e := p.download(t.Context(), c, dir); got != "READY" || e != nil {
			t.Fatal(got, e)
		}
		if _, e := os.Lstat(p.file(dir) + ".part"); !os.IsNotExist(e) {
			t.Fatal("stale partial file")
		}
		if has, ok := p.displayed(dir); !has || !ok {
			t.Fatal("missing")
		}
	}
	if count != 2 {
		t.Fatal("unexpected network requests", count)
	}
	if s, e := os.Stat(p.file(dir)); e != nil || s.Mode().Perm() != 0600 {
		t.Fatal("incorrect mode", e)
	}
	if e := p.stage(dir); e != nil {
		t.Fatal(e)
	}
	if b, e := os.ReadFile("addon.zip"); e != nil || string(b) != data {
		t.Fatal("bad staged bytes", e)
	}
	if e := os.WriteFile(p.file(dir), []byte(strings.Repeat("x", len(data))), 0600); e != nil {
		t.Fatal(e)
	}
	if e := p.stage(dir); e == nil {
		t.Fatal("accepted corrupted file")
	}
	if has, ok := p.displayed(dir); !has || ok {
		t.Fatal("bad cache still marked ready")
	}
	if e := p.remove(dir); e != nil {
		t.Fatal(e)
	}
	if has, _ := p.displayed(dir); has {
		t.Fatal("cached after delete")
	}
}

func TestRejectBrokenDownloads(t *testing.T) {
	for _, test := range []struct{ kind, expected string }{
		{"redirect", "UNAVAILABLE"}, {"missing", "UNAVAILABLE"}, {"html", "INVALID"}, {"short", "INVALID"}, {"long", "INVALID"}, {"corrupt", "INVALID"},
	} {
		t.Run(test.kind, func(t *testing.T) {
			p, dir, data := sample(t)
			if e := privateDir(dir, true); e != nil {
				t.Fatal(e)
			}
			if e := os.WriteFile(p.file(dir), []byte("older version"), 0600); e != nil {
				t.Fatal(e)
			}
			client := localPacks(t, func(w http.ResponseWriter, r *http.Request) {
				switch test.kind {
				case "redirect":
					http.Redirect(w, r, "https://example.invalid/", 302)
				case "missing":
					http.NotFound(w, r)
				case "html":
					io.WriteString(w, "<html>gateway</html>")
				case "short":
					io.WriteString(w, data[:len(data)-8])
				case "long":
					w.(http.Flusher).Flush()
					io.WriteString(w, data+"extra")
				case "corrupt":
					io.WriteString(w, "X"+data[1:])
				}
			})
			if got, e := p.download(t.Context(), client, dir); got != test.expected || e == nil {
				t.Fatal(got, e)
			}
			if _, e := os.Stat(p.file(dir) + ".part"); !os.IsNotExist(e) {
				t.Fatal("leftover temporary data")
			}
			if b, e := os.ReadFile(p.file(dir)); e != nil || string(b) != "older version" {
				t.Fatal("replaced prior data")
			}
		})
	}
}

func TestCancelInFlight(t *testing.T) {
	t.Chdir(t.TempDir())
	p, dir, data := sample(t)
	ctx, cancel := context.WithTimeout(t.Context(), 5*time.Second)
	defer cancel()
	client := localPacks(t, func(w http.ResponseWriter, r *http.Request) {
		io.WriteString(w, data[:2048])
		w.(http.Flusher).Flush()
		<-r.Context().Done()
	})
	go cancelWatch(ctx, cancel)
	done := make(chan string, 1)
	go func() { got, _ := p.download(ctx, client, dir); done <- got }()
	for {
		st, e := os.Stat(p.file(dir) + ".part")
		if e == nil && st.Size() == 2048 {
			break
		}
		if ctx.Err() != nil {
			t.Fatal("did not stream")
		}
		time.Sleep(10 * time.Millisecond)
	}
	if e := os.WriteFile("transfer.cancel", nil, 0600); e != nil {
		t.Fatal(e)
	}
	if result := <-done; result != "CANCELLED" || ctx.Err() != context.Canceled {
		t.Fatal(result, ctx.Err())
	}
	if files, e := os.ReadDir(dir); e != nil || len(files) != 0 {
		t.Fatal("partial data left behind")
	}
}

func TestCachePathChecks(t *testing.T) {
	p, dir, data := sample(t)
	if err := privateDir(dir, true); err != nil {
		t.Fatal(err)
	}
	other := filepath.Join(t.TempDir(), "other.zip")
	if err := os.WriteFile(other, []byte(data), 0600); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(other, p.file(dir)); err != nil {
		t.Fatal(err)
	}
	if _, e := p.verified(dir); e == nil {
		t.Fatal("accepted symlink")
	}
	if err := p.remove(dir); err != nil {
		t.Fatal(err)
	}
	if b, e := os.ReadFile(other); e != nil || string(b) != data {
		t.Fatal("changed symlink target")
	}
	bad := filepath.Join(t.TempDir(), "cache")
	if err := os.Symlink(dir, bad); err != nil {
		t.Fatal(err)
	}
	if err := privateDir(bad, true); err == nil {
		t.Fatal("accepted linked directory")
	}
}
