---
name: kernel-rattle
description: "Run a static Rattle program on kernel-rattle, a small proved x86-64 kernel in QEMU, or change that kernel. Use when someone wants to try a Rattle executable without Linux below it, asks which system calls the kernel answers, or edits its .rt, .antt or assembly files."
license: GPL-3.0-only
---

# kernel-rattle

A kernel that runs one static, position-independent Linux executable in user mode and answers its system calls. It needs
x86-64 Linux with QEMU and a built checkout of [Rattle](https://github.com/anthropics/rattle) at commit `3237c1496` in
`../rattle`.

## Run a program

1. `bazel build //kernel` checks the proofs and makes `bazel-bin/kernel/kernel`.
2. `./exec.sh PROGRAM ARGUMENTS < INPUT` runs the program. Arguments that name files go along, and new files come back. The exit
   status is the program's, and 128 plus a signal's number if it died.
3. `MEMORY=3G ./exec.sh ..` gives the machine more memory. The program can use up to 1 GiB of it.
4. `tests/compare.sh PROGRAM ARGUMENTS` runs it on Linux and on the kernel, and shows any difference.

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
