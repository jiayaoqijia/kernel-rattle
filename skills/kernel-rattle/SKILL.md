---
name: kernel-rattle
description: "Run static Rattle programs on kernel-rattle, a small proved x86-64 kernel in QEMU, alone, in a pipeline or with a FAT disk, or change that kernel. Use when someone wants to try a Rattle executable without Linux below it, asks which system calls the kernel answers, or edits its .rt, .antt or assembly files."
license: GPL-3.0-only
---

# kernel-rattle

A kernel that runs up to eight static, position-independent Linux executables in user mode and answers their system calls. It needs
x86-64 Linux with QEMU and a built checkout of [Rattle](https://github.com/anthropics/rattle) at commit `3237c1496` in
`../rattle`.

## Run a program

1. `bazel build //kernel` checks the proofs and makes `bazel-bin/kernel/kernel`.
2. `./exec.sh PROGRAM ARGUMENTS < INPUT` runs the program. Arguments that name files go along, and new files come back. The exit
   status is the program's, and 128 plus a signal's number if it died.
3. `./exec.sh A '|' B '&' C` runs several: `'|'` joins A's output to B's input, and `'&'` separates. Quote both. The status is the
   last program's.
4. `DISK=IMAGE ./exec.sh ..` adds a disk with a FAT volume. Its files are under `/disk/`, and changes are on it when all programs
   have ended. Status 74 means that not all of them are. Try it on a copy of the image.
5. `MEMORY=3G ./exec.sh ..` gives the machine more memory than 1 GiB. All programs together can use up to 1 GiB. A program that
   finds no memory ends with 137.
6. `tests/compare.sh PROGRAM ARGUMENTS` runs it on Linux and on the kernel, and shows any difference. `tests/pipes.sh` does so for a
   pipeline.

Words are split at spaces, so no name or argument can have one.

"kernel: not a program that this kernel can load" means that it is dynamic or not position-independent. If a program fails
early, look for a system call that the [table](../../README.md#system-calls) doesn't have: `strace` on Linux lists them.

## Change the kernel

- `bazel run //kernel:kernel.dev -- --only calls-read` tries the proofs of the functions whose names begin so. Only
  `bazel build //kernel` gives a verdict.
- A new system call needs an arm in `answer` of `kernel/src/calls.rt`, a predicate in `kernel/specs/Calls.antt`, and its proof in
  `kernel/proofs/Calls.antt`.
- Never weaken a contract of `kernel/src/machine.rt` to fit the kernel, or strengthen one without checking `stub/stub.S`: they are
  axioms, and a false one voids every proof.
- Tell the user what is proved and what is assumed as [SOUNDNESS.md](../../SOUNDNESS.md) puts it. Don't call the kernel
  production ready.
