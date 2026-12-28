#!/usr/bin/env python3
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# nmi.py: sends non-maskable interrupts, one after the other, while a program makes system calls with a stack pointer of zero. Some
# of them come between the system call and the kernel's own stack. None may be noticed.

import os, socket, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
with tempfile.TemporaryDirectory() as box:
    subprocess.run(["gcc", "-nostdlib", "-static", "-o", "nmi", here + "/nmi.S"], cwd=box, check=True)
    door = box + "/monitor"
    env = dict(os.environ, QEMU_OPTIONS=f"-monitor unix:{door},server,nowait")
    run = subprocess.Popen([here + "/../exec.sh", "nmi"], cwd=box, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    begun = run.stdout.read(1)  # Before that the machine still starts, and has no gates
    sent = 0
    try:
        with socket.socket(socket.AF_UNIX) as monitor:
            monitor.connect(door)
            monitor.settimeout(5)
            while run.poll() is None:
                monitor.sendall(b"nmi\n")
                sent += 1
                got = b""
                while got.count(b"(qemu)") < 1:
                    more = monitor.recv(4096)
                    if not more:
                        break
                    got += more
    except OSError:
        pass
    said = run.communicate(timeout=60)[0]
    good = run.returncode == 0 and begun == b"!" and not said and sent > 1000
    print(f"{sent} non-maskable interrupts, status {run.returncode}" + ("" if good else f": {(begun + said)[:300]}"))
    sys.exit(not good)
