import tempfile,subprocess,time,json,zipfile,shutil
from pathlib import Path
with tempfile.TemporaryDirectory() as d:
 root=Path(d)
 app=Path("clyde.models").resolve()
 for part in ["bin","assets"]:(root/part).symlink_to(app/part)
 (root/"backend").mkdir()
 h=root/"backend/helper.sh"
 s=(app/"backend/helper.sh").read_text()
 s=s.replace("/opt/games/usr/appstore/webapps/clyde.models",d).replace("/run/clyde-models",d).replace("/usr/tesla/UI/assets/ap_visualization.zip",d+"/base.zip").replace("/opt/unreal-apviz/UnrealApViz/Content",d+"/content").replace("/var/log/unreal-apviz/current",d+"/log")
 s=s.replace("/opt/unreal-apviz/UnrealApViz/Binaries/Linux/UnrealApViz","/bin/sh").replace("/usr/bin/godot","/bin/sh")
 mock="""
stock(){ return 0; }
dv(){ case "$1" in VAPI_shiftState) cat gear;; GUI_apVizAlive) echo true;; *) cat setting;; esac; }
run(){ [ "$(cat running)" = "$1" ]; }
sleep(){ /bin/sleep 0.01; }
timeout(){
 case "$2" in
 sdv) echo "$4" >setting;;
 sv) if [ -f fault ]; then rm fault;return 1;fi
 basename "$4" >running
 if [ -L "$pak" ] && [ ! -f bad ]; then echo 'Spawned Ego Model: BP_Poppyseed_C' >> "$log";else echo 'Spawned Ego Model: BP_Bayberry_C' >> "$log";fi;;
 *) return 1;;
 esac
}
mounted(){ test -L "$1"; }
mount(){ mv "$3" "$3.orig" && ln -s "$2" "$3"; }
umount(){ unlink "$1" && mv "$1.orig" "$1"; }
hash(){ case "$1" in "$god"|"$pak"|"$dir/$chunk") return 0;; *) local line; line=$(sha256sum "$1"); [ "$(echo "$line"|cut -d' ' -f1)" = "$2" ];; esac; }
"""
 h.write_text(s.replace('if [ "$'+'{1:-}" = worker',mock+'\nif [ "$'+'{1:-}" = worker'))
 assert mock in h.read_text()
 for k,v in [('running','apviz'),('gear','D'),('setting','false'),('content/Paks/pakchunk0-Linux.pak','base'),('content/TeslaPaks/PoppyseedEgo.pak','ego')]:
  f=root/k;f.parent.mkdir(exist_ok=True,parents=True);f.write_text(v)
 with zipfile.ZipFile(root/'base.zip','w') as z:
  z.writestr('Ego/Bayberry/Bayberry.tscn','body');z.writestr('keep','untouched')
 def call(c):return json.loads(subprocess.check_output(['bash',h,c],stderr=subprocess.DEVNULL))
 def check(c,msg):
  assert call(c)['queued']
  for i in range(150):
   time.sleep(.03);st=call('status')
   if not st['busy']:break
  assert st['msg']==msg,(c,st,(root/'job.log').read_text())
  print(c,msg,st['engine'],st['model'])
 check('Unreal','PARK')
 (root/'gear').write_text('P')
 (root/'fault').touch();check('Unreal','ROLLBACK')
 for path in sorted((app/'assets').glob('*.zip')):
  check(path.stem,'APPLIED')
  with zipfile.ZipFile(root/'base.zip') as z:assert z.read('keep')==b'untouched' and z.read('Ego/Bayberry/Bayberry.tscn')!=b'body'
  check('Unreal','RESTORE_FIRST');check('restore','RESTORED')
 check('Unreal','ENGINE_OK')
 (root/'bad').touch();check('roadster','ROLLBACK');(root/'bad').unlink()
 check('roadster','APPLIED');check('restore','RESTORED');check('Godot','ENGINE_OK')
 (root/'base.zip').rename(root/'original');(root/'base.zip').symlink_to(root/'original');check('Unreal','FOREIGN')
