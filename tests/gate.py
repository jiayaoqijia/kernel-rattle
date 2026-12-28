#!/usr/bin/env python3
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# gate.py [KERNEL]: compares the kernel that was built with what ../machine proves something about: the bytes of `gate.S`, where they
# lie, and where its data lies. The build doesn't tie the two together, so this does.

import os, re, subprocess, sys

here = os.path.dirname(os.path.abspath(__file__))
kernel = sys.argv[1] if len(sys.argv) > 1 else here + "/../bazel-bin/kernel/kernel"
text = open(here + "/../machine/src/Stub/Gate.antt").read()
proved = bytes(int(x, 16) for x in re.search(r"^bytes = \[(.*?)^\]", text, re.S | re.M)[1].replace("# 8", "").replace(",", " ").split())
base = int(re.search(r"^base = (\d+)", text, re.M)[1])
bad = 0


def expect(what, found, wanted):
    global bad
    if found != wanted:
        print(f"{what}: {found}, but the proofs are about {wanted}")
        bad = 1


sections = subprocess.run(["readelf", "-SW", kernel], capture_output=True, text=True, check=True).stdout
at, offset, size = (int(x, 16) for x in re.search(r"\.gate +PROGBITS +([0-9a-f]+) ([0-9a-f]+) ([0-9a-f]+)", sections).groups())
expect("the gate's address", hex(at), hex(base))
with open(kernel, "rb") as f:
    f.seek(offset)
    linked = f.read(size)
# After what is proved come three jumps to the rest of the kernel, of 5 bytes each.
expect("the gate's length", size, len(proved) + 15)
expect("the gate's bytes", linked[: len(proved)].hex(), proved.hex())

symbols = {}
for line in subprocess.run(["nm", kernel], capture_output=True, text=True, check=True).stdout.splitlines():
    where, _, name = line.split(maxsplit=2)
    symbols.setdefault(name, []).append(int(where, 16))
for name, where in {
    "machine_run": base, "system_call": 0x4010021A, "trap": 0x40100288, "leave": 0x401002D4, "traps": 0x40100360, "other": 0x40100660,
    "kernel_root": 0x40205000, "registers": 0x40206000, "task": 0x4020E400, "kernel_stack": 0x4020E468,
    "program_stack": 0x4020E470, "frame": 0x4020E478, "saved": 0x4020E480, "in_program": 0x4020E488,
}.items():
    if where not in symbols.get(name, []):
        expect(name, [hex(x) for x in symbols.get(name, [])], hex(where))

if not bad:
    print(f"the gate: {len(proved)} bytes, the ones that the proofs are about")
sys.exit(bad)
