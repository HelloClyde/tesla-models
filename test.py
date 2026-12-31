import tempfile,subprocess,time,json,zipfile,shutil,hashlib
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
 s=s.replace('/var/log/apviz/current',d+'/godlog')
 mock="""
stock(){ return 0; }
dv(){ case "$1" in VAPI_parkBrakeApplied) cat brake;; VAPI_vehicleSpeed) echo '<invalid>';; VAPI_driveRailOn) cat rail;; VAPI_parkBrakeSpinner|DAS_dualParkBrakeFailureRequiresDriverAssistance) echo false;; VAPI_shiftState) cat gear;; GUI_apVizAlive) echo true;; *) cat setting;; esac; }
run(){ [ "$(cat running)" = "$1" ]; }
sleep(){ /bin/sleep 0.01; }
timeout(){
 case "$2" in
 /usr/local/bin/car-is-parked) echo parked;;
 sdv) echo "$4" >setting;;
 sv) if [ -f fault ]; then rm fault;return 1;fi
 basename "$4" >running
 if [ -f model ] && is_y "$(cat model)" && [ ! -e silent ]; then
   if [ -e rotate ]; then mv "$godlog" "$godlog.old"; fi
   if [ -e outdated ]; then
     echo "ClydeY ready $(cat model)" >> "$godlog"
   else
     echo "ClydeY ready $(cat model) finish=bounded-v1" >> "$godlog"
   fi
 fi
 if [ -L "$pak" ] && [ ! -f bad ]; then echo 'Spawned Ego Model: BP_Poppyseed_C' >> "$log";else echo 'Spawned Ego Model: BP_Bayberry_C' >> "$log";fi;;
 *) return 1;;
 esac
}
mounted(){ test -L "$1"; }
mount(){ mv "$3" "$3.orig" && ln -s "$2" "$3"; }
gemini(){ test -f gemini; }
umount(){ if [ -f occupied ]; then [ "$1" = -l ] || return 1;shift;fi; unlink "$1" && mv "$1.orig" "$1"; }
hash(){ case "$1" in "$god"|"$pak"|"$dir/$chunk") return 0;; *) local line; line=$(sha256sum "$1"); [ "$(echo "$line"|cut -d' ' -f1)" = "$2" ];; esac; }
"""
 h.write_text(s.replace('if [ "$'+'{1:-}" = worker',mock+'\nif [ "$'+'{1:-}" = worker'))
 assert mock in h.read_text()
 for k,v in [('running','apviz'),('gear','D'),('setting','false'),('content/Paks/pakchunk0-Linux.pak','base'),('content/TeslaPaks/PoppyseedEgo.pak','ego')]:
  f=root/k;f.parent.mkdir(exist_ok=True,parents=True);f.write_text(v)
 fixtures=['Ego/Y/Model_Y_High.tscn','Ego/Y_High/ModelY_High.tscn','Ego/Wheels/Wheel_Gemini.tscn']
 real=all((Path('original')/p).is_file() for p in fixtures)
 (root/'godlog').write_text("ClydeY ready su27 finish=bounded-v1\n")
 with zipfile.ZipFile(root/'base.zip','w') as z:
  z.writestr('Ego/Bayberry/Bayberry.tscn','body');z.writestr('keep','untouched')
  if real:
   for p in fixtures:z.writestr(p,(Path('original')/p).read_bytes())
 stock_hash=hashlib.sha256((root/'base.zip').read_bytes()).hexdigest()
 def call(c):return json.loads(subprocess.check_output(['bash',h,c],stderr=subprocess.DEVNULL))
 def check(c,msg):
  assert call(c)['queued']
  for i in range(150):
   time.sleep(.03);st=call('status')
   if not st['busy']:break
  assert not st['busy'] and st['msg']==msg,(c,st,(root/'job.log').read_text())
  if msg in ['RESTORED','NOT_LOADED','ROLLBACK','RESOURCE','NO_LOG']:
   assert st['model']=='factory' and hashlib.sha256((root/'base.zip').read_bytes()).hexdigest()==stock_hash
  print(c,msg,st['engine'],st['model'])
 check('Unreal','PARK')
 (root/'gear').write_text('P')
 (root/'fault').touch();check('Unreal','ROLLBACK')
 for path in sorted((app/'assets').glob('arc*.zip')):
  check(path.stem,'APPLIED')
  with zipfile.ZipFile(root/'base.zip') as z:assert z.read('keep')==b'untouched' and z.read('Ego/Bayberry/Bayberry.tscn')!=b'body'
  check('Unreal','RESTORE_FIRST');check('restore','RESTORED')
 (root/'gemini').touch();check('arcydx6','WHEELS')
 if real:
  (root/'silent').touch()
  check('su27','NOT_LOADED')
  (root/'silent').unlink()
  (root/'outdated').touch()
  check('su27','NOT_LOADED')
  (root/'outdated').unlink()
  (root/'godlog').rename(root/'backup.log')
  check('bastion','NO_LOG')
  (root/'backup.log').rename(root/'godlog')
  (root/'fault').touch()
  check('bastion','ROLLBACK')
  (root/'rotate').touch()
 for m in ['su27','bastion','gt','touring','trail']:
  if not real:
   check(m,'RESOURCE')
   continue
  check(m,'APPLIED')
  if (root/'rotate').exists():(root/'rotate').unlink()
  with zipfile.ZipFile(root/'base.zip') as z:
   assert z.read('Ego/Bayberry/Bayberry.tscn')==b'body'
   assert z.read(fixtures[-1])==(Path('original')/fixtures[-1]).read_bytes()
   for name in fixtures[:2]:assert ('kind = "'+m+'"').encode() in z.read(name)
  check('Unreal','RESTORE_FIRST')
  check('restore','RESTORED')
 (root/'gemini').unlink()
 check('arcydx6','APPLIED')
 (root/'gear').write_text('<invalid>');(root/'brake').write_text('true');(root/'rail').write_text('true')
 check('restore','PARK')
 (root/'rail').write_text('false');(root/'brake').write_text('false');check('restore','PARK')
 (root/'brake').write_text('true');(root/'occupied').touch()
 assert call('status')['parking']=='parked'
 check('restore','RESTORED');check('Unreal','PARK')
 (root/'gear').write_text('P');(root/'occupied').unlink()
 check('Unreal','ENGINE_OK')
 (root/'bad').touch();check('roadster','ROLLBACK');(root/'bad').unlink()
 check('roadster','APPLIED');check('restore','RESTORED');check('Godot','ENGINE_OK')
 (root/'base.zip').rename(root/'original');(root/'base.zip').symlink_to(root/'original');check('Unreal','FOREIGN')
