"""Opt-in public download check. --save also keeps verified packs for local tests."""
import argparse,concurrent.futures,hashlib,json,os,subprocess,tempfile
from pathlib import Path

base=Path(__file__).resolve().parent
app=Path(os.environ.get('APP_PATH',base/'clyde.models')).resolve()
tool=app/'bin/model-merge'
catalog=json.loads((app/'assets/catalog.json').read_bytes())

def verify(save=False):
    with tempfile.TemporaryDirectory() as tmp:
        root=Path(tmp)
        cache=root/'WebApp.clyde.models/models'
        def command(op,ident):
            result=subprocess.run([tool,'cache',op,cache,ident],cwd=tmp,capture_output=True,text=True,timeout=200)
            if result.returncode:
                raise RuntimeError((op,ident,result.stdout,result.stderr))
            return result.stdout.strip()
        assert json.loads(command('status',''))['cached']==[] and not cache.exists()
        def fetch(model):
            ident=model['id']
            assert command('get',ident)=='READY'
            payload=cache/(ident+'.zip')
            assert payload.stat().st_size==model['size']
            assert hashlib.sha256(payload.read_bytes()).hexdigest()==model['hash']
            assert payload.stat().st_mode&0o777==0o600
            print('PASS',ident,payload.stat().st_size,flush=True)
        with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
            list(pool.map(fetch,catalog))
        result=json.loads(command('status',''))
        assert not result['broken'] and sorted(result['cached'])==sorted(m['id'] for m in catalog)
        assert not list(cache.glob('*.part'))
        if save:
            dest=base/'packs/v1'
            dest.mkdir(exist_ok=True,parents=True)
            for m in catalog:
                name=m['id']+'.zip'
                payload=(cache/name).read_bytes()
                if (dest/name).exists():
                    if (dest/name).read_bytes()!=payload:
                        raise RuntimeError('Refusing to overwrite a different model: '+name)
                else:
                    with (dest/name).open('xb') as f:
                        f.write(payload)
        (root/'paks').mkdir()
        for model in catalog:
            ident=model['id']
            before=(cache/(ident+'.zip')).stat().st_ino
            assert command('get',ident)=='READY'
            assert (cache/(ident+'.zip')).stat().st_ino==before
            command('stage',ident)
            if ident=='roadster':
                assert hashlib.sha256((root/'roadster.pak').read_bytes()).hexdigest()=='719e0b6df255de675a522c76215f92534cf438e379a38277319950995e85f2f0'
                assert hashlib.sha256((root/'paks/pakchunk99-Linux_P.pak').read_bytes()).hexdigest()=='c99920f69161d9ed36ab81b7e1140da0b173aa689c6370b4342366ea4a31c111'
            else:
                assert hashlib.sha256((root/'addon.zip').read_bytes()).hexdigest()==model['hash']
            assert command('remove',ident)=='REMOVED'
        assert not list(cache.iterdir())
        print('PASS public downloads, offline reuse, staging and deletion',len(catalog),sum(m['size'] for m in catalog))

if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--save',action='store_true')
    verify(parser.parse_args().save)
