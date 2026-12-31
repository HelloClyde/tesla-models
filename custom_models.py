"""Self-contained addons for the two Model Y scenes. No factory files in the package."""
from pathlib import Path
import hashlib, json, zipfile, io

src=Path('models-src')
a=Path('clyde.models')
prefix='Ego/ClydeY/'
addons={
 'su27':('苏-27 侧卫','双发战斗机 · 27',('Rig.gd','Vesper.scn'),['前侧','尾焰','挂载']),
 'bastion':('堡垒 317','履带坦克 · 317',('Rig.gd','Bastion.scn'),['前侧','开舱','履带']),
 'gt':('赤焰 GT','运动套件 · 随动尾翼',('Kit.gd','Kit1Body.mesh','Kit1Wing.mesh'),['后侧','前侧','尾翼']),
 'touring':('冰川 Touring','旅行套件 · 行李架',('Kit.gd','Kit2Body.mesh'),['前侧','后侧','开门']),
 'trail':('荒野 Trail','越野套件 · 车顶装备',('Kit.gd','Kit3Body.mesh'),['前侧','后侧','开门'])
}
def build(reimport=False):
    groups=[]
    for ident,(name,desc,files,views) in addons.items():
        dest=a/'assets'/(ident+'.zip')
        existing={}
        if dest.exists() and not reimport:
            with zipfile.ZipFile(dest) as z:
                assert sorted(z.namelist())==sorted(prefix+f for f in files)
                assert z.testzip() is None
                if z.read(prefix+files[0])==(src/files[0]).read_bytes():
                    existing=None
                else:
                    existing={f:z.read(prefix+f) for f in files[1:]}
        if existing is not None:
            data=io.BytesIO()
            with zipfile.ZipFile(data,'w') as z:
                for name_in_zip in files:
                    if name_in_zip.endswith('.gd'):
                        b=(src/name_in_zip).read_bytes()
                        assert b.startswith(b'extends Spatial')
                    else:
                        file_in_studio=('app-' if name_in_zip.endswith('.scn') else '')+name_in_zip
                        b=existing[name_in_zip] if existing else (Path('studio/finish')/file_in_studio).read_bytes()
                        assert b[:4]==b'RSRC' and len(b)<48*1024*1024
                    f=zipfile.ZipInfo(prefix+name_in_zip,(2026,12,31,0,0,0))
                    f.create_system=3
                    f.external_attr=0o100644<<16
                    z.writestr(f,b,compress_type=zipfile.ZIP_DEFLATED,compresslevel=6)
            dest.write_bytes(data.getvalue())
        images=[ident+str(i)+'.jpg' for i in range(3)]
        assert all((a/'http'/im).stat().st_size>15000 for im in images)
        special=files[0]=='Rig.gd'
        groups.append(dict(id=ident,name=name,desc=desc,images=images,views=views,engine='Godot',family='y',preview3d=special,appearance='fixed' if special else 'factory',hash=hashlib.sha256(dest.read_bytes()).hexdigest()))
    return groups

def update(reimport=False):
    catalog=a/'assets/catalog.json'
    old=json.loads(catalog.read_bytes())
    keep=[m for m in old if m['id'] not in addons]
    assert len(keep)==11 and len(set(m['id'] for m in keep))==11
    items=build(reimport)+keep
    catalog.write_bytes((json.dumps(items,ensure_ascii=False,indent=2)+'\n').encode())
    public=[{k:v for k,v in m.items() if k!='hash'} for m in items]
    (a/'http/catalog.js').write_bytes(('const catalog='+json.dumps(public,ensure_ascii=False)+';\n').encode())
    return items

if __name__=='__main__':
    import sys
    update('--import' in sys.argv)
