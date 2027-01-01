package main

import (
	"archive/zip"
	"bytes"
	"crypto/sha256"
	"fmt"
	"io"
	"os"
	"path"
	"regexp"
	"strconv"
	"strings"
)

// The Model Y edition is an additive patch to the two known factory scenes.
// No factory scene, wheel, vehicle script, paint, or plate is distributed here.
var yScenes = map[string]string{
	"Ego/Y/Model_Y_High.tscn":     "e726d1667915270c5a1eff9f93047dc68b8a9136e4c5df140ac0bfb46be2de73",
	"Ego/Y_High/ModelY_High.tscn": "1b7972defc8d230918e9609e4f444e6fbf601da73e312f389be02c0861c44fb0",
}
var parts = map[string][]string{
	"su27": {"Rig.gd", "Vesper.scn"}, "bastion": {"Rig.gd", "Bastion.scn"},
	"gt":      {"Kit.gd", "Kit1Body.mesh", "Kit1Wing.mesh"},
	"touring": {"Kit.gd", "Kit2Body.mesh"}, "trail": {"Kit.gd", "Kit3Body.mesh"},
}

const prefix = "Ego/ClydeY/"

var loadSteps = regexp.MustCompile(`^\[gd_scene load_steps=([0-9]+) format=2\]`)

func patchScene(input []byte, name, id string) ([]byte, error) {
	if len(parts[id]) == 0 || fmt.Sprintf("%x", sha256.Sum256(input)) != yScenes[name] {
		return nil, fmt.Errorf("unexpected Model Y scene %s", name)
	}
	s := string(input)
	h := loadSteps.FindStringSubmatch(s)
	if h == nil || strings.Contains(s, "id=701]") || strings.Contains(s, "ClydeY") ||
		!strings.Contains(s, `[node name="ROOT"`) || !strings.Contains(s, `lf_wheel_path = NodePath("Spatials/Wheel_LF_Spatial")`) {
		return nil, fmt.Errorf("unexpected structure in %s", name)
	}
	steps, e := strconv.Atoi(h[1])
	if e != nil {
		return nil, e
	}
	head := fmt.Sprintf("[gd_scene load_steps=%d format=2]\n\n[ext_resource path=\"res://%s%s\" type=\"Script\" id=701]", steps+1, prefix, parts[id][0])
	s = head + s[len(h[0]):]
	offset := strings.Index(s, "[editable ")
	if offset < 0 {
		offset = len(s)
	}
	// Only a new child. Keep the root script, original paths, and all signal bindings intact.
	addon := fmt.Sprintf("\n[node name=\"ClydeY\" type=\"Spatial\" parent=\".\"]\nscript = ExtResource( 701 )\nkind = %q\n\n", id)
	return []byte(s[:offset] + addon + s[offset:]), nil
}
func patchFile(w *zip.Writer, v *zip.File, id string) error {
	if v.UncompressedSize64 > 128<<10 {
		return fmt.Errorf("oversized scene")
	}
	r, e := v.Open()
	if e != nil {
		return e
	}
	defer r.Close()
	data, e := io.ReadAll(io.LimitReader(r, 128<<10+1))
	if e != nil {
		return e
	}
	data, e = patchScene(data, v.Name, id)
	if e != nil {
		return e
	}
	dst, e := w.Create(v.Name)
	if e != nil {
		return e
	}
	_, e = io.Copy(dst, bytes.NewReader(data))
	return e
}
func build(base, overlay, out, id string) error {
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
	allowed := map[string]bool{}
	for _, name := range parts[id] {
		allowed[prefix+name] = true
	}
	custom := len(allowed) > 0
	if !custom && id != "arc" {
		return fmt.Errorf("unknown profile")
	}
	if len(mod.File) > 128 || custom && len(mod.File) != len(allowed) {
		return fmt.Errorf("unexpected overlay length")
	}
	var size uint64
	for _, f := range mod.File {
		n := f.Name
		valid := allowed[n]
		if !custom {
			valid = (strings.HasPrefix(n, "Ego/Arc/") || strings.HasPrefix(n, "Ego/Wheels/") || strings.HasPrefix(n, "Ego/Wheels_Bayberry/") || strings.HasPrefix(n, "Ego/v2023/Wheels/") || n == "Ego/Bayberry/Bayberry.tscn") &&
				(strings.HasSuffix(n, ".tscn") || strings.HasSuffix(n, ".mesh") || strings.HasSuffix(n, ".tres") || n == "Ego/Arc/Socket.gd")
		}
		if !valid || path.Clean(n) != n || strings.ContainsAny(n, "\\:\x00") || strings.Contains(n, "..") || replace[n] || !f.Mode().IsRegular() || f.UncompressedSize64 == 0 || f.UncompressedSize64 > 48<<20 {
			return fmt.Errorf("unexpected entry %s", n)
		}
		size += f.UncompressedSize64
		if size > 64<<20 {
			return fmt.Errorf("overlay too large")
		}
		replace[n] = true
	}
	if !custom && !replace["Ego/Bayberry/Bayberry.tscn"] {
		return fmt.Errorf("no body")
	}
	f, e := os.OpenFile(out, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0644)
	if e != nil {
		return e
	}
	done := false
	defer func() {
		f.Close()
		if !done {
			os.Remove(out)
		}
	}()
	w := zip.NewWriter(f)
	hasBody := false
	patched := map[string]bool{}
	for _, v := range src.File {
		if custom {
			if strings.HasPrefix(v.Name, prefix) || patched[v.Name] {
				return fmt.Errorf("scene collision %s", v.Name)
			}
			if _, ok := yScenes[v.Name]; ok {
				if e = patchFile(w, v, id); e != nil {
					return e
				}
				patched[v.Name] = true
				replace[v.Name] = true
				continue
			}
		}
		if v.Name == "Ego/Bayberry/Bayberry.tscn" {
			hasBody = true
		}
		if !replace[v.Name] {
			if e = w.Copy(v); e != nil {
				return e
			}
		}
	}
	if (custom && len(patched) != len(yScenes)) || (!custom && !hasBody) {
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
	done = true
	return nil
}
func main() {
	if len(os.Args) >= 2 && os.Args[1] == "cache" {
		os.Exit(cacheCommand(os.Args[2:]))
	}
	if len(os.Args) != 4 && len(os.Args) != 5 {
		os.Exit(2)
	}
	id := "arc"
	if len(os.Args) == 5 {
		id = os.Args[4]
	}
	if e := build(os.Args[1], os.Args[2], os.Args[3], id); e != nil {
		fmt.Fprintln(os.Stderr, e)
		os.Exit(1)
	}
}
