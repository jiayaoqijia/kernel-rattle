#!/usr/bin/env python3
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

"""terminal.py: types into the shell on the kernel, through a terminal, and looks at what it shows."""

import os, pty, re, select, sys, time

here = os.path.dirname(os.path.abspath(__file__))
child, terminal = pty.fork()
if child == 0:
    os.execv(os.path.join(here, "..", "shell.sh"), ["shell.sh"])
import fcntl, struct, termios
fcntl.ioctl(terminal, termios.TIOCSWINSZ, struct.pack("HHHH", 24, 80, 0, 0))
seen, bad = "", 0


def expect(pattern, what, limit=30):
    global seen, bad
    end = time.time() + limit
    while time.time() < end:
        match = re.search(pattern, seen, re.S)
        if match:
            seen = seen[match.end():]
            return
        if select.select([terminal], [], [], 0.2)[0]:
            try:
                seen += os.read(terminal, 65536).decode("utf-8", "replace")
            except OSError:
                break
    print("%s: not there, but %r" % (what, seen[-300:]))
    bad += 1


def type_in(text):
    os.write(terminal, text.encode())


expect(r"# ", "the prompt", 60)
type_in("echo $((6 * 7))\r"); expect(r"\n42\r?\n.*# ", "a command")
type_in("echo wrnog\x7f\x7f\x7f\x7frong | tr a-z A-Z\r"); expect(r"\nWRONG", "a corrected line"); expect("# ", "the prompt")
type_in("\x1b[A\r"); expect(r"\nWRONG", "the last command again"); expect("# ", "the prompt")
type_in("cat\r"); time.sleep(1); type_in("abd\x7fc\r"); expect(r"c\r?\nabc", "a line for cat"); type_in("\x04"); expect("# ", "the end of cat's input")
type_in("sleep 100\r"); time.sleep(1); type_in("\x03"); expect("# ", "sleep interrupted", 10)
type_in("while :; do :; done\r"); time.sleep(1); type_in("\x03"); expect("# ", "a loop interrupted", 10)
type_in("echo one > a; mkdir d; ls\r"); expect(r"a\W.*bin.*d\W.*etc", "a list"); expect("# ", "the prompt")
type_in("read x; echo got $x\r"); time.sleep(0.5); type_in("words here\r"); expect(r"\ngot words here", "read"); expect("# ", "the prompt")
type_in("stty size; tty\r"); expect(r"\d+ \d+", "the size"); expect("# ", "the prompt")
type_in("exit 6\r")
_, status = os.waitpid(child, 0)
if os.waitstatus_to_exitcode(status) != 6:
    print("status %r, not 6" % status); bad += 1
print("a session at a terminal, %d things wrong" % bad)
sys.exit(bad != 0)
