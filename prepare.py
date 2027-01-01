from pathlib import Path
import hashlib,tarfile,zipfile,io,json,shutil
import custom_models
custom_models.packs.mkdir(exist_ok=True,parents=True)
a=Path('clyde.models')
for sub in ['http','backend','assets','bin']:(a/sub).mkdir(parents=True,exist_ok=True)
def write(name,v):(a/name).write_bytes((json.dumps(v,ensure_ascii=False,indent=2)+'\n').encode())
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(Path('arc.tgz').read_bytes())=='5f150f1818c24edf970276e1c52007edfc26894840c59a8901601fb7014ee978'
t=tarfile.open('arc.tgz')
pics={sha(b):b for b in (t.extractfile(n).read() for n in t.getnames() if n.endswith('.jpg'))}
models=[]
for n in t.getnames():
 if not n.endswith('model.json'): continue
 m=json.load(t.extractfile(n))['model']
 key=m['id']
 b=t.extractfile(n.replace('model.json','files.zip')).read()
 z=zipfile.ZipFile(io.BytesIO(b))
 assert len(z.namelist())==len(m['files']) and all(sha(z.read(f['path']))==f['sha256'] for f in m['files'])
 assert m['requires']['base_sha256']==['c87b77f94d0cb5871e52e81ac01ff29b68f5fd1f41a77a7e33fe004ced9eabf0']
 (custom_models.packs/(key+'.zip')).write_bytes(b)
 images=[]
 for i,item in enumerate(m['preview']['spin']):
  dest=key+str(i)+'.jpg'
  (a/'http'/dest).write_bytes(pics[item['sha256']])
  images.append(dest)
 models.append(dict(id=key,name=m['name'].split(' · ')[0],desc=m['name'].split(' · ')[1],images=images,engine='Godot',hash=sha(b)))
models.sort(key=lambda v:('arcyv12 arcys1 arcyrs4 arcygt8 arcyn7 arcyr9 arcyc8 arcyfx2 arcynx9 arcydx6'.index(v['id'])))
models.insert(0,dict(id='roadster',name='Roadster',desc='2020 · 电动跑车',images=['roadster.png'],engine='Unreal'))
(a/'http/catalog.js').write_bytes(('const catalog='+json.dumps(models,ensure_ascii=False)).encode())
write('assets/catalog.json',models)
custom_models.update()
