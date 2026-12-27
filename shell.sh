#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# shell.sh [ARGUMENT..]: Linux's busybox on the kernel, unchanged, as a shell with its tools. Without arguments it is a shell
# in this terminal, where Ctrl-A and then x ends the machine. With arguments, they are the shell's: -c 'COMMAND', or a script.
# FOLDER is put in the archive too, and the shell begins there. BUSYBOX names the program, which has to be a static one:
# Ubuntu's package busybox-static has one. KERNEL, MEMORY and DISK are as in exec.sh.
set -u
here=$(cd "$(dirname "$0")" && pwd); kernel=${KERNEL:-$here/bazel-bin/kernel/kernel}
busybox=$(realpath "${BUSYBOX:-$(command -v busybox)}") || { echo "shell.sh: no busybox here" >&2; exit 126; }
box=$(mktemp -d); trap 'rm -rf "$box"' EXIT
mkdir -p "$box/root/bin" "$box/root/tmp" "$box/root/etc"; cp "$busybox" "$box/root/bin/busybox"; chmod 755 "$box/root/bin/busybox"
echo 'root:x:0:0:root:/:/bin/sh' > "$box/root/etc/passwd"
for name in $("$busybox" --list); do [ "$name" = busybox ] || ln "$box/root/bin/busybox" "$box/root/bin/$name"; done
start=/; [ -n "${FOLDER:-}" ] && { mkdir "$box/root/work"; cp -rL "$FOLDER/." "$box/root/work"; start=/work; }
if [ ! -t 0 ] && [ "$(readlink /proc/self/fd/0)" != /dev/null ]; then cat > "$box/root/<stdin>"; fi
(cd "$box/root" && tar -cf "$box/in.tar" --format=ustar --sort=name *) || exit 126
terminal=""
if [ $# = 0 ] && [ -t 0 ]; then terminal=$(stty size | tr ' ' x); [ "${terminal%x*}" = 0 ] && terminal=24x80; fi
TERMINAL=$terminal "$here/run.sh" "$kernel" "$box/in.tar" "${OUTPUT:-$box/out.tar}" "PWD=$start" PATH=/bin HOME=/ TERM="${TERM:-linux}" busybox sh "$@"
