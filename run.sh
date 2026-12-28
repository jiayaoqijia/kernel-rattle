#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# run.sh KERNEL ARCHIVE OUTPUT [NAME=VALUE..] PROGRAM [ARGUMENT..] ['|' or '&' PROGRAM [ARGUMENT..]]..: boots the kernel in QEMU, and
# runs programs of the archive. PWD=.. is the folder that they begin in, and each other NAME=VALUE goes to their environment.
# The files that they make go to OUTPUT, a tar archive. Ends with the last program's status.
# DISK names an image or a device with a FAT volume, whose files the programs find under /disk/.
# QEMU_OPTIONS has more words for QEMU.
# With TERMINAL=ROWSxCOLUMNS, this terminal is the programs'. Ctrl-A and then x ends the machine.
set -u
kernel=$1 archive=$2 output=$3; shift 3
rm -f "$output"
encode() { # Bytes that mean something to the kernel's command line, and all that no terminal shows, as octal numbers
    local LC_ALL=C text=$1 out="" c i
    [[ $text = '|' || $text = '&' || $text =~ ^[A-Za-z0-9_./=:,@%+-]+$ ]] && { printf %s "$text"; return; }
    for ((i = 0; i < ${#text}; i++)); do
        c=${text:i:1}
        if [[ $c = [A-Za-z0-9_./=:,@%+-] ]]; then out+=$c; else printf -v c '\\%03o' "'$c"; out+="\\${c: -3}"; fi
    done
    printf %s "$out"
}
line="kernel.time=$(date +%s)"; input=/dev/null serial=stdio
if [ -n "${TERMINAL:-}" ]; then line+=" kernel.rows=${TERMINAL%x*} kernel.columns=${TERMINAL#*x}"; input=/dev/stdin serial=mon:stdio; fi
for word in "$@"; do line+=" $(encode "$word")"; done
disk=(); [ -n "${DISK:-}" ] && disk=(-drive "file=$DISK,if=none,id=disk,format=raw" -device virtio-blk-pci,drive=disk)
qemu-system-x86_64 -M pc -cpu "${PROCESSOR:-max}" -m "${MEMORY:-2G}" -nodefaults -display none -no-reboot \
    -kernel "$kernel" -initrd "$archive" -append "$line" -serial "$serial" \
    -chardev file,id=errors,path=/dev/fd/2,append=on -serial chardev:errors -debugcon "file:$output" \
    "${disk[@]}" ${QEMU_OPTIONS:-} -device isa-debug-exit,iobase=0xf4,iosize=4 <"$input"
if [ $(( $? % 2 )) = 0 ]; then echo "run.sh: QEMU didn't end as the kernel ends it" >&2; exit 126; fi
# The last byte is the status.
exit "$(tail -c 1 "$output" | od -An -tu1)"
