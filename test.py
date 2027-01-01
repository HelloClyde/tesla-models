import tempfile,subprocess,time,json,zipfile,shutil,hashlib,os,fcntl
from pathlib import Path
with tempfile.TemporaryDirectory() as d:
 root=Path(d)
 app=Path(os.environ.get("APP_PATH","clyde.models")).resolve()
 packs=Path(os.environ.get("PACK_DIR","packs/v1")).resolve()
 cache=root/'store/models'
 catalog=json.loads((app/'assets/catalog.json').read_bytes())
 assert len(catalog)==16 and not list(app.rglob('*.zip')) and not list(app.rglob('*.pak'))
 if not packs.is_dir():raise SystemExit('Run python3 test_downloads.py --save or set PACK_DIR to the verified ZIP directory')
 for part in ["bin","assets"]:(root/part).symlink_to(app/part)
 (root/"backend").mkdir()
 h=root/"backend/helper.sh"
 s=(app/"backend/helper.sh").read_text()
 s=s.replace("/opt/games/usr/appstore/webapps/clyde.models",d).replace("/run/clyde-models",d).replace("/usr/tesla/UI/assets/ap_visualization.zip",d+"/base.zip").replace("/opt/unreal-apviz/UnrealApViz/Content",d+"/content").replace("/var/log/unreal-apviz/current",d+"/log")
 s=s.replace("/opt/unreal-apviz/UnrealApViz/Binaries/Linux/UnrealApViz","/bin/sh").replace("/usr/bin/godot","/bin/sh")
 s=s.replace('/var/log/apviz/current',d+'/godlog')
 s=s.replace('/opt/games/var/WebApp.clyde.models/models',str(cache))
 assert 'cache='+str(cache) in s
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
  if msg in ['RESTORED','NOT_LOADED','ROLLBACK','RESOURCE','NO_LOG','NEED_DOWNLOAD']:
   assert st['model']=='factory' and hashlib.sha256((root/'base.zip').read_bytes()).hexdigest()==stock_hash
  print(c,msg,st['engine'],st['model'])
 def transfer(action,code):
  assert call(action)['queued'],action
  for i in range(3000 if os.environ.get('CHECK_PACK_URL')=='1' else 150):
   time.sleep(.04);st=call('status')
   if not st['transfer']['active']:break
  assert not st['transfer']['active'] and st['transfer']['code']==code,(action,st,(root/'transfer.log').read_text())
  assert st['transfer']['id']==action.split(':')[1]
  print(action,code,st['model'])
  return st
 assert call('status')['files']['cached']==[] and not cache.exists()
 assert call('get:su27')=={'error':'PARK'}
 for arg in ('get:','get:../su27','get:su27:other','remove:../x','get:roadster.zip','remove:Godot','cancel:restore','get:https://example.org/x','transfer','worker'):
  assert subprocess.run(['bash',h,arg],capture_output=True).returncode==64,arg
 check('Unreal','PARK')
 (root/'gear').write_text('P')
 check('su27','NEED_DOWNLOAD')
 assert not cache.exists()
 cache.mkdir(parents=True)
 for m in catalog:
  source=packs/(m['id']+'.zip')
  assert m['size']==source.stat().st_size and hashlib.sha256(source.read_bytes()).hexdigest()==m['hash']
  shutil.copyfile(source,cache/source.name)
 assert sorted(call('status')['files']['cached'])==sorted(m['id'] for m in catalog)
 assert transfer('get:su27','READY')['msg']=='NEED_DOWNLOAD'
 assert 'su27' not in transfer('remove:su27','REMOVED')['files']['cached']
 assert not (cache/'su27.zip').exists() and (cache/'bastion.zip').is_file()
 (cache/'su27.zip').write_bytes(bytes((packs/'su27.zip').stat().st_size))
 assert call('status')['files']['broken']==['su27']
 check('su27','NEED_DOWNLOAD')
 (root/'msg').write_text('CHECK')
 assert call('get:su27')=={'error':'CHECK'} and call('status')['msg']=='CHECK'
 (root/'msg').write_text('')
 transfer('remove:su27','REMOVED')
 if os.environ.get('CHECK_PACK_URL')=='1':
  transfer('get:su27','READY')
 else:
  shutil.copyfile(packs/'su27.zip',cache/'su27.zip')
 assert 'su27' in call('status')['files']['cached']
 assert (root/'running').read_text()=='apviz' and (root/'setting').read_text()=='false'
 assert not (root/'model').exists() and not (root/'base.zip').is_symlink()
 (root/'fault').touch();check('Unreal','ROLLBACK')
 for path in sorted(packs.glob('arc*.zip')):
  check(path.stem,'APPLIED')
  with zipfile.ZipFile(root/'base.zip') as z:assert z.read('keep')==b'untouched' and z.read('Ego/Bayberry/Bayberry.tscn')!=b'body'
  assert call('remove:'+path.stem)=={'error':'IN_USE'}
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
 with (root/'transfer.lock').open('a') as lock:
  fcntl.flock(lock.fileno(),fcntl.LOCK_EX)
  (root/'transfer.state').write_text('su27 get RUNNING\n')
  (cache/'su27.zip.part').write_bytes(bytes(321))
  st=call('status')
  assert st['transfer']['active'] and st['files']['received']==321
  for action in ['Unreal','get:gt','remove:gt','bastion']:
   assert call(action)=={'error':'BUSY'}
  assert call('cancel:bastion')=={'error':'FINISHED'}
  assert call('cancel:su27')['queued'] and (root/'transfer.cancel').exists()
  check('restore','RESTORED')
 assert call('status')['transfer']['code']=='INTERRUPTED'
 assert transfer('remove:su27','REMOVED')['model']=='factory'
 assert not (cache/'su27.zip.part').exists()
 check('arcydx6','APPLIED')
 (root/'gear').write_text('<invalid>');(root/'brake').write_text('true');(root/'rail').write_text('true')
 check('restore','PARK')
 (root/'rail').write_text('false');(root/'brake').write_text('false');check('restore','PARK')
 (root/'brake').write_text('true');(root/'occupied').touch()
 assert call('status')['parking']=='parked'
 check('restore','RESTORED');check('Unreal','PARK')
 (root/'gear').write_text('P');(root/'occupied').unlink()
 check('Unreal','ENGINE_OK')
 transfer('remove:roadster','REMOVED')
 check('roadster','NEED_DOWNLOAD')
 shutil.copyfile(packs/'roadster.zip',cache/'roadster.zip')
 (root/'bad').touch();check('roadster','ROLLBACK');(root/'bad').unlink()
 check('roadster','APPLIED');check('restore','RESTORED');check('Godot','ENGINE_OK')
 (root/'base.zip').rename(root/'original');(root/'base.zip').symlink_to(root/'original');check('Unreal','FOREIGN')
 print('PASS cache, verification, removal, lock handling, recovery, Godot and Unreal')
