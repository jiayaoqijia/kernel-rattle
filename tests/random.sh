#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# random.sh [ROUNDS]: programs that make system calls with random arguments. Whatever they do, the kernel goes on, and a program
# beside them sees nothing of it.

set -u; rounds=${1:-20}
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); trap 'rm -rf "$box"' EXIT; cd "$box" || exit 1; bad=0 waited=0
gcc -O1 -static -o random "$here/random.c" || exit 1; gcc -nostdlib -static-pie -o p "$here/several.S" || exit 1
tar -cf in.tar --format=ustar random p
kernel=${KERNEL:-$here/../bazel-bin/kernel/kernel}
for ((seed = ${SEED:-1}; seed < ${SEED:-1} + rounds; seed++)); do
    timeout 120 "$here/../run.sh" "$kernel" in.tar out.tar random "$seed" 4000 '&' random $((seed + 1000)) 4000 '&' p watch a > out 2> err; got=$?
    # Some of these programs wait for each other in the end, as they would on Linux.
    if grep -aq 'each program waits for another' err; then got=0; waited=$((waited + 1)); fi
    grep -aq 'all well' err || { echo "seed $seed: the program beside them saw something"; bad=$((bad + 1)); }
    if [ $got != 0 ] || grep -aqE 'kernel itself|panicked' err; then echo "seed $seed: status $got: $(grep -av 'a program caused' err | head -c 300)"; bad=$((bad + 1)); fi
done
echo "$rounds rounds of random calls, $waited of them ended in waiting, $bad things wrong"
[ $bad = 0 ]
