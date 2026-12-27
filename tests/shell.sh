#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# shell.sh [SCRIPT..]: runs the scripts of scripts/ with busybox's shell and tools, on Linux and on the kernel, each in a copy of
# its folder. The output with the errors, the status and every file must be the same.

set -u
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); trap 'rm -rf "$box"' EXIT; bad=0 n=0
busybox=$(realpath "${BUSYBOX:-$(command -v busybox)}") || { echo "no busybox here"; exit 1; }
[ $# = 0 ] && set -- "$here"/scripts/*.sh
mkdir -p "$box/bin"; cp "$busybox" "$box/bin/busybox"; for name in $("$busybox" --list); do [ "$name" = busybox ] || ln "$box/bin/busybox" "$box/bin/$name"; done
for script in "$@"; do
    name=$(basename "$script" .sh); n=$((n + 1)); rm -rf "$box/linux" "$box/one" "$box/two"; mkdir -p "$box/linux/scripts" "$box/one"
    cp "$script" "$box/linux/scripts/$name.sh"; cp -r "$box/linux/scripts" "$box/one/"
    (umask 022; ulimit -c 0; cd "$box/linux/scripts" && env -i PATH="$box/bin" HOME=/ TERM=linux "$box/bin/busybox" sh -c ". ./$name.sh" > "$box/linux.out" 2> "$box/linux.err" < /dev/null); want=$?
    FOLDER=$box/one OUTPUT=$box/out.tar "$here/../shell.sh" -c "cd scripts; . ./$name.sh" > "$box/kernel.out" 2> "$box/kernel.err" < /dev/null; got=$?
    mkdir "$box/two"; cp -r "$box/one" "$box/two/work"; tar -xf "$box/out.tar" -C "$box/two" 2> /dev/null
    [ $got = $want ] || { echo "$name: status $got, not $want"; bad=$((bad + 1)); }
    # Linux's shell names itself in some errors by another path.
    for part in out err; do
        diff <(sed "s,$box/bin/busybox,sh," "$box/linux.$part") "$box/kernel.$part" > "$box/diff" || { echo "$name: another $part"; head -${LINES_SHOWN:-20} "$box/diff"; bad=$((bad + 1)); }
    done
    # What a script removed is still in the copy that went to the kernel, so only this direction counts.
    (cd "$box/linux" && find . -type f) | while read -r f; do cmp "$box/linux/$f" "$box/two/work/$f" || echo wrong; done | grep . && bad=$((bad + 1))
done
echo "$n scripts, $bad things wrong"
[ $bad = 0 ]
