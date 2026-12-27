#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# exec.sh PROGRAM [ARGUMENT..] ['|' or '&' PROGRAM [ARGUMENT..]]..: runs up to eight programs on the kernel as if they ran here.
# Each word that names a file is put in the archive, under that name. The files that the programs make are written here
# afterwards. The status is the last program's.
# A standard input that isn't a terminal goes along whole.
# KERNEL names the kernel, MEMORY the machine's size, and DISK an image with a FAT volume, whose files are under /disk/.
set -u
here=$(cd "$(dirname "$0")" && pwd); kernel=${KERNEL:-$here/bazel-bin/kernel/kernel}
box=$(mktemp -d); trap 'rm -rf "$box"' EXIT
folder=$(pwd -P); names=("$folder")
for a in "$@"; do
    [ -f "$a" ] || continue
    [[ $a = /* ]] || a=$folder/$a
    [[ " ${names[*]} " = *" $a "* ]] || names+=("$a")
done
input=()
if [ ! -t 0 ] && [ "$(readlink /proc/self/fd/0)" != /dev/null ]; then cat > "$box/<stdin>"; input=(-C "$box" "<stdin>"); fi
tar -chf "$box/in.tar" -P --format=ustar --no-recursion "${names[@]}" "${input[@]}" || exit 126
"$here/run.sh" "$kernel" "$box/in.tar" "$box/out.tar" "PWD=$folder" "$@"; status=$?
tar -xf "$box/out.tar" -P --no-same-owner --touch 2>/dev/null
exit $status
