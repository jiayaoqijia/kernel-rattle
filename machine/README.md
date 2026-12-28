# The border between the kernel and its programs, proved

[`../stub/gate.S`](../stub/gate.S) is the assembly that enters a program and comes back from it. This folder proves what it does,
against the formal model of the x86-64 processor that comes with Rattle. The proofs are about the bytes in the built kernel, and
AnTT checks them:

```bash
bazel build //machine        # Checks the proofs. The first time it also checks the model's libraries, which takes some minutes
python3 tests/gate.py        # Compares the bytes and addresses of the built kernel with those of the proofs
```

## What is proved

@THEOREMS@

All of this holds for whatever the processor may do within the model: each choice that Intel's and AMD's manuals leave open, and
each order of the memory accesses of one instruction. "Never faults" is part of each statement.

## What it assumes

- **The model** describes the processor. Its authors tested it against real chips, and say in its `CLAIM.md` where it may differ. They also say
  that it doesn't show that a kernel confines hostile code on a real chip.
- **One instruction after the other.** Between two instructions the proofs let nothing else happen: no non-maskable interrupt, no
  machine check, and no write by a device to the memory that the code uses. Other interrupts are off in the kernel. A load gives what
  was last stored, as it does on one processor.
- **Addresses.** An access to the kernel's memory finds its own place, in the kernel's tables and in each program's.
  @TRANSLATION@
- **The start.** `stub.S` sets up the control registers, the tables and the memory as `Ours`, `Room` and `Segments` say. Nothing proves
  that. It runs once, and the tests would hardly pass otherwise.
- **The contract of `machine_run` stays an axiom** of the kernel's verdict. These theorems are about the same code, but no theorem
  joins the two: that a program in user mode changes only the memory that its tables let it write is a statement about every
  instruction that a program can use, and that isn't proved here.

## Where to look

@FILES@

`src/Execution` and `src/Instructions` are Rattle's own library of rules for user code, changed for the kernel's privilege level. They
keep their copyright and license (Apache-2.0), as each file says. The rest is GPL-3.0-only, like the kernel.
