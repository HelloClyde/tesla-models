package main

import (
	"archive/zip"
	"fmt"
	"io"
	"os"
	"path"
	"strings"
)

func build(base, overlay, out string) error {
	src, e := zip.OpenReader(base)
	if e != nil {
		return e
	}
	defer src.Close()
	mod, e := zip.OpenReader(overlay)
	if e != nil {
		return e
	}
	defer mod.Close()
	replace := map[string]bool{}
	for _, f := range mod.File {
		n := f.Name
		if !strings.HasPrefix(n, "Ego/") || path.Clean(n) != n || strings.Contains(n, "..") || replace[n] || !f.Mode().IsRegular() || !(strings.HasSuffix(n, ".tscn") || strings.HasSuffix(n, ".mesh") || strings.HasSuffix(n, ".tres") || n == "Ego/Arc/Socket.gd") {
			return fmt.Errorf("unexpected entry %s", n)
		}
		replace[n] = true
	}
	if !replace["Ego/Bayberry/Bayberry.tscn"] {
		return fmt.Errorf("no body")
	}
	f, e := os.OpenFile(out, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0644)
	if e != nil {
		return e
	}
	defer f.Close()
	w := zip.NewWriter(f)
	hasBody := false
	for _, v := range src.File {
		if v.Name == "Ego/Bayberry/Bayberry.tscn" {
			hasBody = true
		}
		if !replace[v.Name] {
			if e = w.Copy(v); e != nil {
				return e
			}
		}
	}
	if !hasBody {
		return fmt.Errorf("base mismatch")
	}
	for _, v := range mod.File {
		if e = w.Copy(v); e != nil {
			return e
		}
	}
	if e = w.Close(); e != nil {
		return e
	}
	if e = f.Close(); e != nil {
		return e
	}
	r, e := zip.OpenReader(out)
	if e != nil {
		return e
	}
	defer r.Close()
	for _, v := range r.File {
		if replace[v.Name] {
			rd, err := v.Open()
			if err != nil {
				return err
			}
			_, err = io.Copy(io.Discard, rd)
			rd.Close()
			if err != nil {
				return err
			}
			delete(replace, v.Name)
		}
	}
	if len(replace) > 0 {
		return fmt.Errorf("incomplete")
	}
	return nil
}
func main() {
	if len(os.Args) != 4 {
		os.Exit(2)
	}
	if e := build(os.Args[1], os.Args[2], os.Args[3]); e != nil {
		fmt.Fprintln(os.Stderr, e)
		os.Exit(1)
	}
}
