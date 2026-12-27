#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# ordinary.sh: builds ordinary.c with glibc, for fixed addresses and for any, and with musl if there is one, and runs each on
# Linux and on the kernel. The output and the status must be the same.

set -u
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); trap 'rm -rf "$box"' EXIT; bad=0 n=0
busybox=$(realpath "${BUSYBOX:-$(command -v busybox)}"); mkdir "$box/linux" "$box/kernel"
build() { "$@" -w -O2 -o "$box/$name" "$here/ordinary.c" -lm; }
name=glibc build gcc -static || exit 1
name=glibc-anywhere build gcc -static-pie || exit 1
command -v musl-gcc > /dev/null && { name=musl build musl-gcc -static || exit 1; name=musl-anywhere build musl-gcc -static-pie || exit 1; }
for name in glibc glibc-anywhere musl musl-anywhere; do
    [ -f "$box/$name" ] || continue
    n=$((n + 1)); cp "$box/$name" "$box/linux/"; cp "$box/$name" "$box/kernel/"
    (cd "$box/linux" && "$busybox" sh -c "SOME=thing ./$name 2>&1; echo status \$?") > "$box/linux.out" 2> /dev/null < /dev/null
    FOLDER=$box/kernel "$here/../shell.sh" -c "SOME=thing ./$name 2>&1; echo status \$?" > "$box/kernel.out" 2> "$box/kernel.err"
    sed -i 's/ (core dumped)//' "$box/linux.out"
    diff "$box/linux.out" "$box/kernel.out" || { echo "$name: another output: $(head -c 300 "$box/kernel.err")"; bad=$((bad + 1)); }
done
echo "$n programs with a C library, $bad things wrong"
[ $bad = 0 ]
