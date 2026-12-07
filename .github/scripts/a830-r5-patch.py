from pathlib import Path
import re, sys, hashlib
p=Path(sys.argv[1]); data=p.read_bytes(); s=data.decode('utf-8')
if hashlib.sha256(data).hexdigest()!=sys.argv[2]:
    raise SystemExit('R5: source hash mismatch; refusing to patch')
def once(pattern, repl):
    global s
    s,n=re.subn(pattern,repl,s,flags=re.M)
    if n!=1: raise SystemExit(f'R5: anchor count {n}: {pattern}')
assert re.search(r'^#define\s+KGSL_VA_MAX_SLICES\s+64\s*$',s,re.M)
assert re.search(r'^#define\s+KGSL_VA_SLICE_MIN\s+\(2ull\s*<<\s*30\)\s*$',s,re.M)
assert re.search(r'static\s+uint64_t\s+g_va_slices_used\s*;',s)
assert re.search(r'unsigned\s+want\s*=\s*KGSL_VA_SLICES\s*;',s)
assert re.search(r'1ull\s*<<\s*i\b',s)
assert 'A830-R5-VA64' not in s
once(r'^(#define\s+KGSL_VA_SLICES\s+)32([ \t]*)$',r'\g<1>KGSL_VA_MAX_SLICES\2')
# Keep the existing log text searchable and add an unambiguous binary marker.
once(r'"VA slices: %u x %lluGB over VBO 0x%"', '"A830-R5-VA64: VA slices: %u x %lluGB over VBO 0x%"')
p.write_bytes(s.encode('utf-8'))
print('A830-R5-VA64: source patch applied')
