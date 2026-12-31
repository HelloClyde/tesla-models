package main

import (
	"archive/zip"
	"crypto/sha256"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func archive(t *testing.T, name string, entries map[string]string) {
	t.Helper()
	f, err := os.Create(name)
	if err != nil {
		t.Fatal(err)
	}
	z := zip.NewWriter(f)
	for key, val := range entries {
		w, err := z.Create(key)
		if err != nil {
			t.Fatal(err)
		}
		if _, err := io.WriteString(w, val); err != nil {
			t.Fatal(err)
		}
	}
	if err = z.Close(); err != nil {
		t.Fatal(err)
	}
	if err = f.Close(); err != nil {
		t.Fatal(err)
	}
}
func TestModelY(t *testing.T) {
	d := t.TempDir()
	base, addon, out := filepath.Join(d, "base.zip"), filepath.Join(d, "addon.zip"), filepath.Join(d, "out.zip")
	const wheel = "Ego/Wheels/Wheel_Gemini.tscn"
	orig := yScenes
	t.Cleanup(func() { yScenes = orig })
	yScenes = map[string]string{}
	src := map[string]string{wheel: "factory", "Ego/Bayberry/Bayberry.tscn": "other vehicle"}
	for k := range orig {
		src[k] = "[gd_scene load_steps=6 format=2]\n[node name=\"ROOT\" type=\"Spatial\"]\nlf_wheel_path = NodePath(\"Spatials/Wheel_LF_Spatial\")\n[editable path=\"Body\"]\n"
		yScenes[k] = fmt.Sprintf("%x", sha256.Sum256([]byte(src[k])))
	}
	archive(t, base, src)
	for id, required := range parts {
		payload := map[string]string{}
		for _, v := range required {
			payload[prefix+v] = "local part"
		}
		archive(t, addon, payload)
		if err := build(base, addon, out, id); err != nil {
			t.Fatal(err)
		}
		zi, err := zip.OpenReader(out)
		if err != nil {
			t.Fatal(err)
		}
		if len(zi.File) != len(src)+len(required) {
			t.Fatal("extra files")
		}
		for _, e := range zi.File {
			reader, err := e.Open()
			if err != nil {
				t.Fatal(err)
			}
			data, err := io.ReadAll(reader)
			reader.Close()
			if err != nil {
				t.Fatal(err)
			}
			body := string(data)
			if _, ok := yScenes[e.Name]; ok {
				if !strings.Contains(body, "load_steps=7") || strings.Count(body, "[node name=\"ClydeY\"") != 1 || !strings.Contains(body, "kind = \""+id+"\"") || strings.Index(body, "[editable") < strings.Index(body, "[node name=\"ClydeY\"") {
					t.Fatal(body)
				}
			} else if body != payload[e.Name]+src[e.Name] {
				t.Fatal("changed unrelated file", e.Name)
			}
		}
		zi.Close()
		if err := build(base, addon, out, id); err == nil {
			t.Fatal("overwrote prior selection")
		}
		if err := os.Remove(out); err != nil {
			t.Fatal(err)
		}
	}
	expectRejected := func(id string) {
		if err := build(base, addon, out, id); err == nil {
			t.Fatal("accepted malformed " + id)
		}
		if _, err := os.Stat(out); !os.IsNotExist(err) {
			t.Fatal("partial output left behind")
		}
	}
	for _, bad := range []string{"../Vesper.scn", wheel, prefix + "Other.gd", "Ego/ClydeY/../Vesper.scn"} {
		archive(t, addon, map[string]string{prefix + "Rig.gd": "part", bad: "bad"})
		expectRejected("su27")
	}
	archive(t, addon, map[string]string{prefix + "Rig.gd": "part", prefix + "Vesper.scn": "part"})
	expectRejected("unknown")
	expectRejected("arc")
	src["Ego/Y/Model_Y_High.tscn"] += "modified"
	archive(t, base, src)
	expectRejected("su27")
	delete(src, "Ego/Y/Model_Y_High.tscn")
	archive(t, base, src)
	expectRejected("su27")
}
