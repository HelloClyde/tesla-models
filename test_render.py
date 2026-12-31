"""Render the actual overlay archives without a car or proprietary test data."""
import os
from pathlib import Path
import shutil
import subprocess
import sys
from tempfile import TemporaryDirectory

base = Path(__file__).resolve().parent
app = Path(os.environ.get("APP_PATH", base / "clyde.models"))
godot = shutil.which(sys.argv[1] if len(sys.argv)>1 else "godot3")
if not godot:
    raise SystemExit("Usage: python3 test_render.py /path/to/godot3 [GLES2|GLES3]")
driver = sys.argv[2] if len(sys.argv)>2 else "GLES2"
assert driver in ("GLES2","GLES3")
with TemporaryDirectory() as work:
    root=Path(work)
    for ident in ["su27","bastion","gt","touring","trail"]:
        shutil.copyfile(app/"assets"/(ident+".zip"),root/(ident+".zip"))
    shutil.copyfile(base/"models-src/test_render.gd",root/"test.gd")
    (root/"project.godot").write_text(
        'config_version=4\n[application]\nconfig/name="Finish regression"\n'
        '[display]\nwindow/size/width=990\nwindow/size/height=590\n')
    p=subprocess.run([str(Path(godot).resolve()),"--no-window","--audio-driver","Dummy",
        "--video-driver",driver,"--script","test.gd"],cwd=root,timeout=48,
        stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
        creationflags=getattr(subprocess,"CREATE_NO_WINDOW",0))
    log=p.stdout.decode("utf8","replace")
    print(log)
    if p.returncode or "PASS livery and fit" not in log or "ERROR" in log or "FAIL " in log:
        raise SystemExit(1)
