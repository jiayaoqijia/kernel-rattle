# The border between the kernel and its programs, proved

[`../stub/gate.S`](../stub/gate.S) is the assembly that enters a program and comes back from it. This folder proves what it does,
against the formal model of the x86-64 processor that comes with Rattle. The proofs are about the bytes in the built kernel, and
AnTT checks them:

```bash
bazel build //machine        # Checks the proofs. The first time it also checks the model's libraries, which takes some minutes
python3 tests/gate.py        # Compares the bytes and addresses of the built kernel with those of the proofs
```

## What is proved

The four theorems are in [`Border.antt`](src/Stub/Border.antt). Each is about a row of instructions, run one after the other by the
model's own cycle: fetch, decode, execute.

| Theorem | From | To | It says |
|:--|:--|:--|:--|
| `enters` | `machine_run` | the program's first instruction | The program runs at privilege level 3. Its general registers, next address, stack pointer and `fs` base are those of its frame, whatever they are, and its x87, SSE and AVX registers are those that were saved last. Only the flags of arithmetic and the direction are its own, and interrupts are on. CR3 names its own tables. The kernel's registers are on the kernel's stack |
| `waits` | | | What `enters` leaves in memory is what the ways back need |
| `returns_after_call` | `system_call` | the kernel's next instruction after its call of `machine_run` | All of the program's registers are in its frame and its area. The kernel has its own registers and stack back, and its own tables. No selector of the program's is left. No other byte of memory has changed, but for two notes |
| `returns_after_trap` | `trap` | the same | The same for exceptions and interrupts, with their number, error code and address |

Between them lies what the processor does by itself:

- [`SyscallCycle.antt`](src/Stub/SyscallCycle.antt): a program's `syscall` leads to `system_call`, with the registers that it needs, unless the instruction
  before it was a load of `ss` (see the end of this page).
- [`Interrupted.antt`](src/Stub/Interrupted.antt) and [`Faults.antt`](src/Stub/Faults.antt): an interrupt, a page fault or any other fault of a program leads through its gate to the
  kernel, with the five or six words on the kernel's stack. Debug traps, breakpoints, `into`, machine checks and double faults are left out.
- [`Gates.antt`](src/Stub/Gates.antt): each of the 48 entries leads to `trap` with its number.
- [`Program.antt`](src/Stub/Program.antt): the state that `enters` leaves is one from which these start.

[`Translation.antt`](src/Stub/Translation.antt) is about the page tables: an access of the kernel to memory from 1 GiB to 4 GiB finds that very address, and an
access of a program to it is refused, in the kernel's tables and in each program's, whatever the processor has cached of them.

Two things are left out of "those that were saved last": x87's pointers to its last instruction, which `xsave` keeps only in part, and
MXCSR's six sticky flags, about which the statement is silent.

All of this holds for whatever the processor may do within the model: each choice that Intel's and AMD's manuals leave open, and
each order of the memory accesses of one instruction. "Never faults" is part of each statement.

## What it assumes

- **The model** describes the processor. Its authors tested it against real chips, and say in its `CLAIM.md` where it may differ. They also say
  that it doesn't show that a kernel confines hostile code on a real chip.
- **One instruction after the other.** Between two instructions the proofs let nothing else happen: no non-maskable interrupt, no
  machine check, and no write by a device to the memory that the code uses. Other interrupts are off in the kernel. A load gives what
  was last stored, as it does on one processor.
- **Addresses.** An access to the kernel's memory finds its own place, in the kernel's tables and in each program's.
  `Translation.antt` proves this for a single access, if memory
  holds the tables. That it holds them through a whole run isn't proved.
- **The start.** `stub.S` sets up the control registers, the tables and the memory as `Ours`, `Room` and `Segments` say. Nothing proves
  that. It runs once, and the tests would hardly pass otherwise.
- **What comes in between.** `returns_after_call` needs that the program has left the kernel's memory alone, and the registers that only a
  kernel can change.
- **The contract of `machine_run` stays an axiom** of the kernel's verdict. These theorems are about the same code, but no theorem
  joins the two: that a program in user mode changes only the memory that its tables let it write is a statement about every
  instruction that a program can use, and that isn't proved here.

## Where to look

| Files in `src/Stub` | |
|:--|:--|
| `World`, `Step`, `Row` | What is assumed of the machine's answers, and how a row of instructions runs |
| `Listing`, `Gate` | The bytes of the built kernel, and the proof that each instruction decodes the same on Intel's and AMD's processors |
| `Simple`, `System`, `Iret`, `Saves`, `Arrive`, `Deliver` | A rule for each instruction, and for what the processor does by itself |
| `Enter`, `Leave`, `Back`, `Gates`, `Theorem` | The phases of each way |
| `Border`, `Ours` | The theorems, and the setup of the processor that they need |

After a change of `gate.S`, build the kernel and run `tools/listing.py ../bazel-bin/kernel/kernel`, which lists the new bytes, and then `tools/make.sh`.

`src/Execution` and `src/Instructions` are Rattle's own library of rules for user code, changed for the kernel's privilege level. They
keep their copyright and [license](LICENSE-APACHE) (Apache-2.0), as each file says. The rest is GPL-3.0-only, like the kernel.

## What the work found

A program can set the trap flag and load `ss` right before a system call. The model allows a processor to hold the debug trap back until the
kernel's first instruction. There the stack pointer is still the program's, so the processor would write the trap's frame to an address
that the program chose, with the kernel's rights. CVE-2018-8897 was a hole of this kind in many systems. It showed here because the theorem about
`syscall` needed one assumption more than expected. The four kinds of traps that can come at that point now have a stack of their own. QEMU doesn't
hold the trap back, so the tests couldn't show it.

As a check of the proofs, 22 bugs were planted in `gate.S`, such as a register saved in the wrong place, the wrong tables, or a missing part of the
vector registers. The proofs refused each of them.
