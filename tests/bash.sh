#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# bash.sh: runs scripts/bash.txt with bash itself, a static one as in Ubuntu's package bash-static, on Linux and on the kernel.

set -u
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); trap 'rm -rf "$box"' EXIT; bad=0
bash=$(command -v bash-static) || { echo "left out: tests/bash.sh, which needs bash-static"; exit 0; }
mkdir "$box/work"; cp "$bash" "$box/work/bash"; cp "$here/scripts/bash.txt" "$box/work/"
(cd "$box/work" && umask 022 && env -i PATH=/bin HOME=/ TERM=linux ./bash bash.txt > "$box/linux.out" 2> "$box/linux.err" < /dev/null; echo $? > "$box/linux.status")
FOLDER=$box/work "$here/../shell.sh" -c 'exec ./bash bash.txt' > "$box/kernel.out" 2> "$box/kernel.err" < /dev/null; echo $? > "$box/kernel.status"
for part in out err status; do diff "$box/linux.$part" "$box/kernel.$part" || { echo "bash: another $part"; bad=1; }; done
echo "a script for bash, $bad things wrong"
[ $bad = 0 ]
