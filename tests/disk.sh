#!/bin/bash
# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# disk.sh [ROUNDS]: programs on the kernel copy files to a FAT volume on its disk, over others, and back. After each round
# Linux checks the volume with fsck.fat, mounts it, and has to find the same bytes as this script does.
# Needs mkfs.fat, fsck.fat, and sudo for the mounts.

set -u; rounds=${1:-2}
here=$(cd "$(dirname "$0")" && pwd); box=$(mktemp -d); cd "$box" || exit 1
trap 'mountpoint -q "$box/linux" && sudo umount "$box/linux"; rm -rf "$box"' EXIT
gcc -O1 -nostdlib -static-pie -ffreestanding -fno-stack-protector -o copy "$here/copy.c" || exit 1
mkdir linux want; bad=0 n=0
options="uid=$(id -u),gid=$(id -g),utf8=1,shortname=mixed"
wrong() { echo "$*"; bad=$((bad + 1)); }
on() { n=$((n + 1)); DISK=disk.img "$here/../exec.sh" "$@" 2> err < /dev/null; }
check() { # Linux's view of the volume
    fsck.fat -n disk.img > fsck < /dev/null || { wrong "$1: fsck.fat: $(head -5 fsck)"; }
    sudo mount -o "loop,ro,$options" disk.img linux || exit 1
    diff -r want linux || wrong "$1: other files"
    sudo umount linux
}
for ((round = 1; round <= rounds; round++)); do
    for kind in "12 1440" "12 4096" "16 20000" "16 65000" "32 70000"; do
        set -- $kind; name="FAT$1 of $2 KiB"
        rm -rf disk.img want; mkdir -p want/folder; mkfs.fat -C -F "$1" disk.img "$2" > /dev/null || exit 1
        head -c $((RANDOM * 9)) /dev/urandom > "want/folder/A_file_with_a_long_name.bin"; head -c 700 "$here/disk.sh" > want/short.txt
        sudo mount -o "loop,$options" disk.img linux && mkdir linux/folder && cp want/short.txt linux/ && cp want/folder/* linux/folder/ && sudo umount linux || exit 1
        # Read, and through a pipe
        on copy "/disk/folder/A_file_with_a_long_name.bin" - | cmp - "want/folder/A_file_with_a_long_name.bin" || wrong "$name: read"
        on copy "/disk/short.txt" - '|' copy - - | cmp - want/short.txt || wrong "$name: read through a pipe"
        # New files, in the root and in a folder, of several sizes. Two programs at the same time
        for size in 0 1 511 512 513 $((RANDOM * 5 + 1)); do
            head -c $size /dev/urandom > local; on copy local "/disk/folder/new_file_$size" || wrong "$name: new file of $size bytes: $? $(cat err)"
            cp local "want/folder/new_file_$size"
        done
        head -c $((RANDOM + 1)) /dev/urandom > one; head -c $((RANDOM + 1)) /dev/urandom > two
        on copy one /disk/one '&' copy two /disk/two || wrong "$name: two programs: $? $(cat err)"
        cp one two want/
        # Over other files, longer and shorter
        head -c 100000 /dev/urandom > local; on copy local /disk/one || wrong "$name: longer: $? $(cat err)"; cp local want/one
        head -c 10 /dev/urandom > local; on copy local /disk/two || wrong "$name: shorter: $? $(cat err)"; cp local want/two
        # What can't work leaves the volume as it was
        on copy /disk/nothing -; [ $? = 2 ] || wrong "$name: a file that isn't there"
        on copy two /disk/nowhere/two; [ $? = 102 ] || wrong "$name: a folder that isn't there"
        check "$name"
        # The shell and its tools do the same to the volume as they do to a folder of Linux
        cat > script <<'X'
cd $D; mkdir new new/inner; cp short.txt new/inner/copy; mv one new/One_with_a_name; mv folder "new/moved folder"; rm two; echo more >> short.txt
mv new/inner new/other; mkdir gone; rmdir gone; mkdir -p a/b/c; echo x > a/b/c/x; rm -r a; echo y > a; find . -type f | sort; find . -type d | sort
rmdir new 2> /dev/null; echo $?; mv short.txt "new/moved folder/A_file_with_a_long_name.bin"; sync; echo late > late; wc -c < late; cat "new/other/copy" | md5sum
X
        D=$box/want "$(command -v busybox)" sh script > linux.out; n=$((n + 1))
        DISK=disk.img "$here/../shell.sh" -c "D=/disk; $(cat script)" > kernel.out 2> err < /dev/null || wrong "$name: the shell: $? $(cat err)"
        diff linux.out kernel.out || wrong "$name: the shell says something else"
        check "$name, after the shell"
    done
done
# A full volume
rm -rf disk.img want; mkdir want; mkfs.fat -C -F 12 disk.img 1440 > /dev/null; head -c 3000000 /dev/urandom > local
on copy local /disk/large; [ $? = 74 ] || wrong "a file larger than the volume"
fsck.fat -n disk.img > fsck < /dev/null || wrong "a full volume: $(head -5 fsck)"
# A file that doesn't fit leaves the old one as it was
cp /etc/services small; on copy small /disk/one || wrong "a small file"; on copy local /disk/one; [ $? = 74 ] || wrong "a file that grows too large"
on copy /disk/one - | cmp - small || wrong "the old file is lost"
# No volume at all
head -c 100000 /dev/urandom > disk.img; cp disk.img before; on copy /disk/one -; [ $? = 2 ] || wrong "no volume"
cmp disk.img before || wrong "a disk without a volume changed"
echo "$n runs with a disk, $bad things wrong"
[ $bad = 0 ]
