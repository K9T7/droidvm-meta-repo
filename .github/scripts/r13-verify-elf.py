#!/usr/bin/env python3
"""Strict ELF64/AArch64 ABI comparison; independent of readelf's display text."""
import pathlib
import struct
import subprocess
import re
import sys

def inspect(path):
    data = pathlib.Path(path).read_bytes()
    assert len(data) >= 64 and data[:7] == b'\x7fELF\x02\x01\x01', f"{path}: not ELF64 little-endian"
    fields = struct.unpack_from('<HHIQQQIHHHHHH', data, 16)
    typ, machine, version, entry, phoff, shoff, flags, ehsize, entsize, count, *_ = fields
    assert machine == 183 and typ in (2, 3) and version == 1, f"{path}: wrong architecture/type"
    assert entsize >= 56 and 0 < count < 65535 and phoff + entsize * count <= len(data)
    interp = []
    for n in range(count):
        ptype, pflags, off, va, pa, filesz, memsz, align = struct.unpack_from('<IIQQQQQQ', data, phoff + entsize*n)
        if ptype == 3:
            assert 0 < filesz <= 4096 and off + filesz <= len(data)
            raw = data[off:off+filesz]
            assert raw.endswith(b'\0') and b'\0' not in raw[:-1]
            interp.append(raw[:-1].decode('ascii'))
    assert len(interp) <= 1
    dynamic = subprocess.check_output(['readelf', '-dW', path], text=True)
    needed = sorted(re.findall(r'\(NEEDED\).*?\[(.*?)\]', dynamic))
    rpaths = re.findall(r'\((?:RPATH|RUNPATH)\).*?\[(.*?)\]', dynamic)
    print(f"{path}: type={typ} machine={machine} interp={interp!r} needed={needed!r} rpath={rpaths!r}", flush=True)
    return (typ, machine, interp, needed, rpaths)

old, new, out = sys.argv[1:]
a, b = inspect(old), inspect(new)
assert a == b, "ELF type, machine, PT_INTERP, DT_NEEDED or library search path mismatch"
pathlib.Path(out, 'ELF-NEEDED.txt').write_text('\n'.join(b[3])+'\n')
pathlib.Path(out, 'ELF-INTERPRETER.txt').write_text(('\n'.join(b[2]) if b[2] else '(no PT_INTERP in either executable)')+'\n')
print("ELF compatibility checks passed")
