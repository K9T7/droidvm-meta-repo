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
p=root
if not p.is_file(): raise SystemExit(f'R5b: collected library missing: {p}')
data=p.read_bytes()
if b'A830-R5-VA64' not in data or b'replacing existing backing' not in data:
    raise SystemExit('R5b: missing R5/R3 marker')
if abi(p)!=base: raise SystemExit('R5b: collected library ABI differs from original')
matches.append(p)
if not matches: raise SystemExit('R5: no ARM64 shared library with matching ABI and both markers')
by_hash={hashlib.sha256(p.read_bytes()).hexdigest():p for p in matches}
if len(by_hash)!=1: raise SystemExit(f'R5: ambiguous ABI-compatible variants: {matches}')
p=next(iter(by_hash.values())); out.mkdir(parents=True,exist_ok=True)
shutil.copyfile(p,out/'libvirglrenderer.so'); print('ABI and R3/R5 markers OK:',p)
