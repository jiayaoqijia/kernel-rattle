#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# run.sh KERNEL ARCHIVE OUTPUT PROGRAM [ARGUMENT..] ['|' or '&' PROGRAM [ARGUMENT..]]..: boots the kernel in QEMU, and runs programs
# of the archive. The files that they make go to OUTPUT, a tar archive. Ends with the last program's status.
# DISK names an image or a device with a FAT volume, whose files the programs find under /disk/.
set -u
kernel=$1 archive=$2 output=$3; shift 3
rm -f "$output"
disk=(); [ -n "${DISK:-}" ] && disk=(-drive "file=$DISK,if=none,id=disk,format=raw" -device virtio-blk-pci,drive=disk)
qemu-system-x86_64 -M pc -cpu "${PROCESSOR:-max}" -m "${MEMORY:-1G}" -nodefaults -display none -no-reboot \
    -kernel "$kernel" -initrd "$archive" -append "$*" -serial stdio \
    -chardev file,id=errors,path=/dev/fd/2,append=on -serial chardev:errors -debugcon "file:$output" \
    "${disk[@]}" -device isa-debug-exit,iobase=0xf4,iosize=4 </dev/null
if [ $(( $? % 2 )) = 0 ]; then echo "run.sh: QEMU didn't end as the kernel ends it" >&2; exit 126; fi
# The last byte is the status.
exit "$(tail -c 1 "$output" | od -An -tu1)"
