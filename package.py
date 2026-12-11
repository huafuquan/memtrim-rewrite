from pathlib import Path
import io,tarfile,plistlib,struct,hashlib,subprocess
r=Path(__file__).parent;out=r/'out';out.mkdir(exist_ok=True)
def tar(entries):
 b=io.BytesIO()
 with tarfile.open(fileobj=b,mode='w:gz') as t:
  dirs={'.'}
  for n in entries: dirs.update(str(p) for p in Path(n).parents)
  for n in sorted(dirs,key=lambda p:(len(Path(p).parts),p)):
   x=tarfile.TarInfo('./'+n+'/');x.type=tarfile.DIRTYPE;x.mode=0o755;t.addfile(x)
  for n,data in entries.items():
   x=tarfile.TarInfo('./'+n);x.size=len(data);x.mode=0o755 if n.endswith('.dylib') or n.endswith('memtrim-rewrite') else 0o644;t.addfile(x,io.BytesIO(data))
 return b.getvalue()
def ar(n,d):
 return (n+'/').ljust(16).encode()+b'0           0     0     100644  '+str(len(d)).ljust(10).encode()+b'`\n'+d+(b'\n' if len(d)%2 else b'')
files={}
for src,dst in [('memtrim-rewrite','usr/bin/memtrim-rewrite'),('MemTrimRewrite.dylib','Library/MobileSubstrate/DynamicLibraries/MemTrimRewrite.dylib')]:
 data=(r/'build'/src).read_bytes();cpu,sub=struct.unpack_from('<II',data,4)
 assert cpu==0x100000c and sub in (0x80000002,2),f'Expected actual Apple arm64e, got {cpu:x}/{sub:x}'
 p=32;signed=False
 for i in range(struct.unpack_from('<I',data,16)[0]):
  cmd,size=struct.unpack_from('<II',data,p);signed|=cmd==0x1d;p+=size
 assert signed,'Unsigned binary'
 files[dst]=data
files['Library/MobileSubstrate/DynamicLibraries/MemTrimRewrite.plist']=plistlib.dumps({'Filter':{'Executables':['SpringBoard']}})
control='''Package: com.memtrim.rewrite
Name: MemTrim Rewrite Experimental
Version: 0.1.0
Architecture: iphoneos-arm64e
Description: Independent conservative memory pressure and SpringBoard cache relief. CLI only; not equivalent to original MemTrim.
Maintainer: MemTrimRewrite
Section: Tweaks
Depends: mobilesubstrate, firmware (>= 15.0), firmware (<< 18.0)
'''+f'Installed-Size: {(sum(map(len,files.values()))+1023)//1024}\n'
path=out/'com.memtrim.rewrite_0.1.0_iphoneos-arm64e.deb'
path.write_bytes(b'!<arch>\n'+ar('debian-binary',b'2.0\n')+ar('control.tar.gz',tar({'control':control.encode()}))+ar('data.tar.gz',tar(files)))
with tarfile.open(out/'MemTrimRewrite-source.tar.gz','w:gz') as t:
 for n in ['MemTrimCore.m','MemTrimSpringBoard.m','build-mac.sh','build-local.sh','package.py','README.md','.github/workflows/build.yml']:
  t.add(r/n,arcname=n)
(out/'SHA256SUMS').write_text(''.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n' for p in sorted(out.iterdir()) if p.suffix in ['.deb','.gz']))
print(path)
