from pathlib import Path
import subprocess, sys, hashlib, shutil
old=Path(sys.argv[1]); root=Path(sys.argv[2]); out=Path(sys.argv[3]); expected=sys.argv[4]
assert hashlib.sha256(old.read_bytes()).hexdigest()==expected

def abi(p):
    h=subprocess.check_output(['readelf','-h',str(p)],text=True)
    assert 'AArch64' in h and 'ELF64' in h and 'DYN' in h,p
    d=subprocess.check_output(['readelf','-d',str(p)],text=True)
    import re
    needed=sorted(re.findall(r'\(NEEDED\).*?\[(.*?)\]',d))
    soname=re.findall(r'\(SONAME\).*?\[(.*?)\]',d)
    syms=subprocess.check_output(['nm','-D','--defined-only','--format=posix',str(p)],text=True)
    exports=sorted((x.split()[0],x.split()[1].upper()) for x in syms.splitlines() if len(x.split())>=2)
    return needed,soname,exports
base=abi(old); matches=[]
for p in sorted(root.rglob('libvirglrenderer.so')):
    if 'unstripped' in p.parts or 'android_arm64' not in str(p) or '_shared' not in str(p): continue
    if b'A830-R5-VA64' not in p.read_bytes(): continue
    if b'replacing existing backing' not in p.read_bytes(): continue
    try:
        if abi(p)==base: matches.append(p)
    except (AssertionError,subprocess.CalledProcessError): pass
if not matches: raise SystemExit('R5: no ARM64 shared library with matching ABI and both markers')
by_hash={hashlib.sha256(p.read_bytes()).hexdigest():p for p in matches}
if len(by_hash)!=1: raise SystemExit(f'R5: ambiguous ABI-compatible variants: {matches}')
p=next(iter(by_hash.values())); out.mkdir(parents=True,exist_ok=True)
shutil.copyfile(p,out/'libvirglrenderer.so'); print('ABI and R3/R5 markers OK:',p)
