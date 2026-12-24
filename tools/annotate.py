#!/usr/bin/env python3
"""annotate thumb2 llvm-objdump output of a mach-o dylib with strings, selectors and symbols"""
import re, struct, subprocess, sys

path = sys.argv[1]
data = open(path, "rb").read()

import os

# stripped binaries have no thumb symbols, so the triple has to say thumb
TRIPLE = os.environ.get("ANNOTATE_TRIPLE", "thumbv7-apple-ios6.0")

def run(*a):
    return subprocess.run(["llvm-objdump", "--triple=" + TRIPLE, *a, path], capture_output=True, text=True).stdout

def rd32(o):
    return struct.unpack_from("<I", data, o)[0] if 0 <= o <= len(data) - 4 else 0

def cstr(o):
    if not (0 < o < len(data)):
        return None
    e = data.find(b"\0", o)
    s = data[o:e]
    if len(s) > 120 or not s or any(c < 9 or (13 < c < 32) or c > 126 for c in s):
        return None
    return s.decode()

secs = {}
cur = None
for l in run("--macho", "--private-headers").splitlines():
    l = l.strip()
    m = re.match(r"sectname (\S+)", l)
    if m: cur = m.group(1); secs.setdefault(cur, {})
    m = re.match(r"(addr|size) (0x[0-9a-f]+)", l)
    if m and cur: secs[cur][m.group(1)] = int(m.group(2), 16)

def sec_of(a):
    for n, s in secs.items():
        if "addr" in s and s["addr"] <= a < s["addr"] + s["size"]:
            return n
    return None

binds = {}
for l in run("--macho", "--bind", "--lazy-bind").splitlines():
    p = l.split()
    for i, t in enumerate(p):
        if t.startswith("0x") and len(p) > i + 3 and p[i + 3].startswith("_") or (t.startswith("0x") and len(p) > i + 2 and p[i+2].startswith("_")):
            pass
    m = re.match(r"\S+\s+\S+\s+(0x[0-9A-Fa-f]+)\s+\S+\s+\S+\s+(\S+)", l)
    if m: binds[int(m.group(1), 16)] = m.group(2)

def describe(a):
    s = sec_of(a)
    if s is None: return None
    if s == "__cstring" or s == "__objc_methname" or s == "__objc_classname":
        return '"%s"' % cstr(a)
    if s == "__cfstring":
        return '@"%s"' % cstr(rd32(a + 8))
    if s == "__objc_selrefs":
        return "SEL " + str(cstr(rd32(a)))
    if s == "__objc_classrefs":
        return "CLASS " + binds.get(a, "?")
    if s in ("__nl_symbol_ptr", "__lazy_symbol"):
        return "PTR " + binds.get(a, "?")
    if s == "__ustring":
        return "ustring"
    v = rd32(a)
    c = sec_of(v)
    if c in ("__cstring", "__objc_methname"):
        return "%s: ptr->%s" % (s, describe(v))
    return "%s+0x%x" % (s, a - secs[s]["addr"])

reg = {}
out = []
for line in run("-d", "--macho", "--symbolize-operands", "--no-show-raw-insn").splitlines():
    m = re.match(r"\s*([0-9a-f]+):\s+(?:[0-9a-f]{2}\s)+(\S+)\s*(.*)", line)
    if not m:
        out.append(line); reg = {} if line.strip().endswith(":") else reg; continue
    addr = int(m.group(1), 16); op = m.group(2); args = m.group(3)
    note = None
    mm = re.match(r"(r\d+|sp|lr|ip|fp|sb|sl)\s*,\s*#(0x[0-9a-f]+|\d+)$", args)
    if op in ("movw", "mov.w", "movs") and mm and op == "movw":
        reg[mm.group(1)] = int(mm.group(2), 0)
    elif op == "movt" and mm and mm.group(1) in reg:
        reg[mm.group(1)] = (reg[mm.group(1)] & 0xffff) | (int(mm.group(2), 0) << 16)
    mm = re.match(r"(r\d+),\s*pc$", args)
    if op in ("add",) and mm and mm.group(1) in reg:
        t = (reg[mm.group(1)] + addr + 4) & 0xffffffff
        reg[mm.group(1)] = t
        note = "0x%x %s" % (t, describe(t))
    mm = re.match(r"(r\d+),\s*\[pc,\s*#(0x[0-9a-f]+)\]", args)
    if op.startswith("ldr") and mm:
        t = ((addr + 4) & ~3) + int(mm.group(2), 0)
        v = rd32(t)
        reg[mm.group(1)] = v
        note = "lit 0x%x" % v
    out.append(line + (("   ; " + note) if note else ""))
print("\n".join(out))
