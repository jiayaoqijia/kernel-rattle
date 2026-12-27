#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# [INPUT=FILE] pipes.sh FOLDER WORDS..: runs a pipeline of the folder's programs on Linux and on the kernel. Each program has
# to be in this folder too. The output and the status must be the same.

set -u
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); trap 'rm -rf "$box"' EXIT
input=$(realpath "${INPUT:-/dev/null}"); line=""
for word in "$@"; do if [ "$word" = '|' ]; then line="$line |"; else line="$line ./$word"; fi; done
bash -c "$line" > "$box/linux" 2> /dev/null < "$input"; want=$?
"$here/../exec.sh" "$@" > "$box/kernel" 2> /dev/null < "$input"; got=$?
if [ $got = $want ] && cmp -s "$box/linux" "$box/kernel"; then echo "$*: the same, status $got, $(stat -c %s "$box/kernel") bytes"; else echo "$*: status $got, not $want, or another output"; exit 1; fi
