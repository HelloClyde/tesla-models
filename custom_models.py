"""Build standalone model packs. Only a pinned catalog and previews ship in the app."""
from pathlib import Path
import hashlib, json, zipfile, io

src=Path('models-src')
a=Path('clyde.models')
packs=Path('packs/v1')
origin='https://raw.githubusercontent.com/HelloClyde/plaidbox-apps/main/models/clyde.models/'
prefix='Ego/ClydeY/'
roadster_files={
    'RoadsterEgo.pak':'719e0b6df255de675a522c76215f92534cf438e379a38277319950995e85f2f0',
    'pakchunk99-Linux_P.pak':'c99920f69161d9ed36ab81b7e1140da0b173aa689c6370b4342366ea4a31c111'
}
def roadster(source=None):
    dest=packs/'roadster.zip'
    if source is not None:
        data=io.BytesIO()
        with zipfile.ZipFile(data,'w') as z:
            for name,digest in roadster_files.items():
                b=(source/name).read_bytes()
                assert hashlib.sha256(b).hexdigest()==digest
                f=zipfile.ZipInfo(name,(2026,12,31,0,0,0))
                f.create_system=3
                f.external_attr=0o100644<<16
                z.writestr(f,b,compress_type=zipfile.ZIP_DEFLATED,compresslevel=6)
        dest.write_bytes(data.getvalue())
    with zipfile.ZipFile(dest) as z:
        assert sorted(z.namelist())==sorted(roadster_files)
        for name,digest in roadster_files.items():
            assert hashlib.sha256(z.read(name)).hexdigest()==digest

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
        dest=packs/(ident+'.zip')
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

def write_catalog(items):
    for m in items:
        assert m['size']>0 and m['size']<=32*1024*1024 and len(m['hash'])==64
    public=[{k:v for k,v in m.items() if k!='hash'} for m in items]
    (a/'http/catalog.js').write_bytes(('const catalog='+json.dumps(public,ensure_ascii=False)+';\n').encode())

def update(reimport=False):
    catalog=a/'assets/catalog.json'
    old=json.loads(catalog.read_bytes())
    keep=[m for m in old if m['id'] not in addons]
    assert len(keep)==11 and len(set(m['id'] for m in keep))==11
    roadster()
    items=build(reimport)+keep
    index=[]
    for m in items:
        dest=packs/(m['id']+'.zip')
        digest=hashlib.sha256(dest.read_bytes()).hexdigest()
        if 'hash' in m:
            assert m['hash']==digest,dest
        m.update(hash=digest,size=dest.stat().st_size)
        index.append(dict(id=m['id'],name=m['name'],engine=m['engine'],size=m['size'],sha256=digest,url=origin+dest.relative_to(packs.parent).as_posix()))
    (packs.parent/'index.json').write_bytes((json.dumps({'version':1,'models':index},ensure_ascii=False,indent=2)+'\n').encode())
    catalog.write_bytes((json.dumps(items,ensure_ascii=False,indent=2)+'\n').encode())
    write_catalog(items)
    return items

if __name__=='__main__':
    import argparse
    parser=argparse.ArgumentParser()
    parser.add_argument('--import',dest='reimport',action='store_true')
    parser.add_argument('--roadster-dir',type=Path)
    args=parser.parse_args()
    packs.mkdir(exist_ok=True,parents=True)
    if args.roadster_dir: roadster(args.roadster_dir)
    update(args.reimport)
