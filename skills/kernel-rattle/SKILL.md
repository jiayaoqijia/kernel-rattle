---
name: kernel-rattle
description: "Run Linux programs, a busybox shell or bash on kernel-rattle, a small proved x86-64 kernel in QEMU, or change that kernel. Use when someone wants to try a static executable or a shell script without Linux below it, asks which system calls the kernel answers or what is proved about it, or edits its .rt, .antt or assembly files."
license: GPL-3.0-only
---

# kernel-rattle

A kernel that runs static Linux executables in user mode and answers their system calls. It needs x86-64 Linux with QEMU and a
built checkout of [Rattle](https://github.com/anthropics/rattle) at commit `3237c1496` in `../rattle`.

## Run something

1. `bazel build //kernel` checks the proofs and makes `bazel-bin/kernel/kernel`.
2. `./shell.sh` starts busybox's shell in this terminal (Ctrl-A, then x ends it). It needs a static `busybox`: on Ubuntu the package
   `busybox-static`. `./shell.sh -c 'COMMAND'` runs one command, and `FOLDER=DIR ./shell.sh ..` takes a folder along, as `/work`.
   What the commands change stays on the kernel's side. `OUTPUT=FILE` keeps the files that they made, as a tar archive.
3. `./exec.sh PROGRAM ARGUMENTS < INPUT` runs one program as if it ran here. Arguments that name files go along, and new files come
   back. The exit status is the program's, and 128 plus a signal's number if it died.
4. `./exec.sh A '|' B '&' C` runs several: `'|'` joins A's output to B's input, and `'&'` separates. Quote both.
5. `DISK=IMAGE` with either script adds a disk with a FAT volume, under `/disk/`. Changes reach it with `sync` or at the end. Try it on
   a copy of the image. Status 74 means that not all files are on the disk.
6. `MEMORY=4G` gives the machine more memory than 2 GiB, which is for files. All programs together have 1 GiB.
7. `tests/shell.sh SCRIPT` runs a script on Linux and on the kernel, and shows any difference. `tests/compare.sh PROGRAM ARGUMENTS`
   does so for a program.

"not a program that this kernel can load" means that it is dynamic: link it with `-static`. If a program fails early, look for a
system call that the [table](../../README.md#system-calls) doesn't have: `strace` on Linux lists them. There are no threads and
no network, so programs in Go don't run.

## Change the kernel

- `bazel run //kernel:kernel.dev -- --only file_calls-read` tries the proofs of the functions whose names begin so. Only
  `bazel build //kernel` gives a verdict.
- A new system call needs an arm in `calls.rt` (or in `programs.rt`, if it is about several programs), a predicate in
  `kernel/specs`, a clause in its contract, and the proof in `kernel/proofs`.
- Never weaken a contract of `kernel/src/machine.rt` to fit the kernel, or strengthen one without checking `stub/stub.S` and `stub/gate.S`: they are
  axioms, and a false one voids every proof.
- Tell the user what is proved and what is assumed as [SOUNDNESS.md](../../SOUNDNESS.md) puts it. Don't call the kernel
  production ready.
