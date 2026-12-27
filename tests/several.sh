#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# several.sh: runs programs of several.S side by side. None may see or change what belongs to another.
# The kernel's status is that of the last program, so each test runs with every program in the last place that matters.

set -u
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); trap 'rm -rf "$box"' EXIT; cd "$box" || exit 1
gcc -nostdlib -static-pie -o p "$here/several.S" || exit 1
bad=0 n=0
check() { # STATUS OUTPUT WORDS..
    local want=$1 text=$2 got; shift 2; n=$((n + 1))
    "$here/../exec.sh" "$@" > out 2> err; got=$?
    if [ $got != "$want" ] || [ "$(md5sum < out)" != "$(printf '%b' "$text" | md5sum)" ] || grep -q 'kernel itself' err; then
        echo "$*: status $got, not $want: $(head -c 100 out) $(head -c 300 err)"; bad=$((bad + 1))
    fi
}
many() { head -c 20000 /dev/zero | tr '\0' "$1"; }

# Eight programs with their own registers and memory, and the timer in between.
check 0 '' p steady a '&' p steady b '&' p steady c '&' p steady d '&' p steady e '&' p steady f '&' p steady g '&' p steady h
if grep -q 'program caused' err; then echo "steady: $(head -c 300 err)"; bad=$((bad + 1)); fi
for last in a b c; do check 0 '' p steady x '&' p steady y '&' p steady $last; done
check 0 '' p leave '&' p find
# Memory comes back as zeros after another program had it. There are 1008 MiB, so these get the same frames.
check 0 '' p dirty '|' p spy
check 0 '' p dirty '|' p again '|' p spy
# When none is left, the program that wants more ends with 137, and the others go on.
check 0 '' p hungry '&' p hungry '&' p steady a
if ! grep -q 'no memory is left' err; then echo "hungry: there was enough: $(head -c 300 err)"; bad=$((bad + 1)); fi
# Many calls of several programs, and pipes that fill up.
check 0 "$(many a)" p chatty a
check 0 "$(many a)" p chatty a '|' p chatty a
check 0 "" p chatty a '|' p steady b
echo "$n groups of programs, $bad of them wrong"
[ $bad = 0 ]
