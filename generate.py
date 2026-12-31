from pathlib import Path
import json,struct,zlib,math,hashlib,re
import custom_models
a=Path('clyde.models')
models=custom_models.update()
ids=[m['id'] for m in models]
assert all(re.fullmatch('[a-z][a-z0-9]{1,16}',v) for v in ids)
for m in models:
 if 'hash' in m:
  assert hashlib.sha256((a/'assets'/(m['id']+'.zip')).read_bytes()).hexdigest()==m['hash']
s=Path('helper.in').read_text('utf8').replace('@HASHES@','\n'.join('    '+m['id']+') sum='+m['hash']+';;' for m in models if 'hash' in m))
s=s.replace('@COMMANDS@','|'.join(ids)).replace('@Y_MODELS@','|'.join(custom_models.addons))
assert not re.search(r'@[A-Z_]+@',s)
(a/'backend/helper.sh').write_bytes(s.encode())
# Vector-like isometric layered emblem drawn directly as PNG.
def chunk(t,b):return struct.pack('>I',len(b))+t+b+struct.pack('>I',zlib.crc32(t+b))
def color(x,y):
 u=abs(x)
 if (u**4+abs(y)**4)>0.98:return (0,0,0,0)
 for level in [-.23,.06,.35]:
  if u<.68 and abs(y-level-.43*u+.25)<.065:return (235,248,255,255)
 if u<.68 and abs(y+.23)<.30-.43*u:return (235,248,255,255)
 return (int(47-22*y),int(103-54*y),int(211-38*y),255)
n=256
raw=b''.join(b'\0'+bytes(v for x in range(n) for v in color(x/128-1,y/128-1)) for y in range(n))
png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',n,n,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
for name in ['icon.png','store_icon.png']:(a/name).write_bytes(png)
