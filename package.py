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
   x=tarfile.TarInfo('./'+n);x.size=len(data);x.uid=x.gid=0;x.uname=x.gname='root';x.mode=0o4755 if n.endswith('memtrim-rewrite-helper') else (0o755 if n.endswith(('.dylib','memtrim-rewrite','MemTrimPreferences')) else 0o644);t.addfile(x,io.BytesIO(data))
 return b.getvalue()
def ar(n,d):
 return (n+'/').ljust(16).encode()+b'0           0     0     100644  '+str(len(d)).ljust(10).encode()+b'`\n'+d+(b'\n' if len(d)%2 else b'')
files={}
for src,dst in [('memtrim-rewrite','usr/bin/memtrim-rewrite'),('memtrim-rewrite-helper','usr/libexec/memtrim-rewrite-helper'),('MemTrimPreferences','Library/PreferenceBundles/MemTrimPreferences.bundle/MemTrimPreferences'),('MemTrimRewrite.dylib','Library/MobileSubstrate/DynamicLibraries/MemTrimRewrite.dylib')]:
 data=(r/'build'/src).read_bytes();cpu,sub=struct.unpack_from('<II',data,4)
 assert cpu==0x100000c and sub in (0x80000002,2),f'Expected actual Apple arm64e, got {cpu:x}/{sub:x}'
 p=32;signed=False
 for i in range(struct.unpack_from('<I',data,16)[0]):
  cmd,size=struct.unpack_from('<II',data,p);signed|=cmd==0x1d;p+=size
 assert signed,'Unsigned binary'
 files[dst]=data
files['Library/MobileSubstrate/DynamicLibraries/MemTrimRewrite.plist']=plistlib.dumps({'Filter':{'Executables':['SpringBoard']}})
bundle='Library/PreferenceBundles/MemTrimPreferences.bundle/'
files[bundle+'Info.plist']=plistlib.dumps({'CFBundleIdentifier':'com.memtrim.rewrite.preferences','CFBundleName':'MemTrimPreferences','CFBundleExecutable':'MemTrimPreferences','CFBundlePackageType':'BNDL','CFBundleVersion':'0.1.3','CFBundleShortVersionString':'0.1.3','NSPrincipalClass':'MTRewritePreferences','MinimumOSVersion':'15.0'})
files['Library/PreferenceLoader/Preferences/MemTrimRewrite.plist']=plistlib.dumps({'entry':{'cell':'PSLinkCell','label':'MemTrim','bundle':'MemTrimPreferences','detail':'MTRewritePreferences','isController':True,'icon':'icon.png'}})
# Tiny deterministic PNG icon at the same location as each consumer; no remote assets.
import zlib
for scale in (1,2,3):
 size=29*scale
 def chunk(k,d):return struct.pack('>I',len(d))+k+d+struct.pack('>I',zlib.crc32(k+d)&0xffffffff)
 raw=b''.join(b'\x00'+bytes([35,145,130,255])*size for _ in range(size))
 png=b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',size,size,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(raw))+chunk(b'IEND',b'')
 name='icon'+('' if scale==1 else '@'+str(scale)+'x')+'.png'
 files[bundle+name]=png
 files['Library/PreferenceLoader/Preferences/'+name.replace('icon','MemTrimRewrite')]=png
# PreferenceLoader looks up the entry icon relative to its own plist.
entry=plistlib.loads(files['Library/PreferenceLoader/Preferences/MemTrimRewrite.plist'])
entry['entry']['icon']='MemTrimRewrite.png'
files['Library/PreferenceLoader/Preferences/MemTrimRewrite.plist']=plistlib.dumps(entry)
control='''Package: com.memtrim.rewrite
Name: MemTrim Rewrite Experimental
Version: 0.1.3
Architecture: iphoneos-arm64e
Description: Independent conservative memory pressure and SpringBoard cache relief. Native three-button Settings panel; not equivalent to original MemTrim.
Maintainer: MemTrimRewrite
Section: Tweaks
Depends: preferenceloader, mobilesubstrate, firmware (>= 15.0), firmware (<< 18.0)
'''+f'Installed-Size: {(sum(map(len,files.values()))+1023)//1024}\n'
path=out/'com.memtrim.rewrite_0.1.3_iphoneos-arm64e.deb'
path.write_bytes(b'!<arch>\n'+ar('debian-binary',b'2.0\n')+ar('control.tar.gz',tar({'control':control.encode()}))+ar('data.tar.gz',tar(files)))
with tarfile.open(out/'MemTrimRewrite-source.tar.gz','w:gz') as t:
 for n in ['MemTrimPreferences.m','Executable.entitlements','VALIDATION.md','SECURITY.md','MemTrimCore.m','PressureRuntime.inc','SBProtocol.inc','PressurePlan.h','test-plan.c','RoundPolicy.h','test-round.c','REVERSE-0.1.2.md','REVERSE-0.1.3.md','MemTrimSpringBoard.m','build-mac.sh','build-local.sh','package.py','README.md','.github/workflows/build.yml']:
  t.add(r/n,arcname=n)
(out/'SHA256SUMS').write_text(''.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n' for p in sorted(out.iterdir()) if p.suffix in ['.deb','.gz']))
print(path)
