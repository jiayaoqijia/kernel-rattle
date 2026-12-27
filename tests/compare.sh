#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# [INPUT=FILE] compare.sh PROGRAM [ARGUMENT..]: runs the program on Linux and on the kernel, in two copies of this folder. The output,
# the errors, the status and every file must be the same.

set -u
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); trap 'rm -rf "$box"' EXIT
program=$(realpath "$1"); shift
input=$(realpath "${INPUT:-/dev/null}")
cp -r . "$box/linux"; cp -r . "$box/kernel"
(cd "$box/linux" && cp "$program" ./program && ./program "$@" > ../linux.out 2> ../linux.err < "$input"; echo $? > ../linux.status)
(cd "$box/kernel" && cp "$program" ./program && "$here/../exec.sh" program "$@" > ../kernel.out 2> ../kernel.err < "$input"; echo $? > ../kernel.status)
bad=0
for part in out status; do cmp -s "$box/linux.$part" "$box/kernel.$part" || { echo "$(basename "$program"): another $part"; bad=1; }; done
diff -r "$box/linux" "$box/kernel" || bad=1
# Times are never the same, so numbers of the errors' text don't count.
diff <(sed 's/[0-9]\+/N/g' "$box/linux.err") <(sed 's/[0-9]\+/N/g' "$box/kernel.err") || bad=1
[ $bad = 0 ] && echo "$(basename "$program") $*: the same, status $(cat "$box/kernel.status"), $(stat -c %s "$box/kernel.out") bytes of output"
exit $bad
