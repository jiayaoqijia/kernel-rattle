# The border between the kernel and its programs, proved

[`../stub/gate.S`](../stub/gate.S) is the assembly that enters a program and comes back from it. This folder proves what it does,
against the formal model of the x86-64 processor that comes with Rattle. The proofs are about a list
of bytes, and AnTT checks them. A test compares the built kernel with that list: all of `gate.S` but its last three jumps.

```bash
bazel build //machine        # Checks the proofs. The first time it also checks the model's libraries, which takes some minutes
python3 tests/gate.py        # Compares the bytes and addresses of the built kernel with those of the proofs
```

## What is proved

**There and back.** The kernel calls `machine_run`, the program runs, something happens, and the kernel goes on behind its call: with the registers,
the stack and the page tables that it had there, and with all that the program had in its registers. [`Chain.antt`](src/Stub/Chain.antt) proves this for the
timer's interrupt (`there_and_back_by_interrupt`), a page fault and a system call. It assumes of the program what `HasRun` says: that
it has changed only what code at privilege level 3 can change, and nothing of the kernel's memory.

The parts are in [`Border.antt`](src/Stub/Border.antt). Each is about a row of instructions, run one after the other by the model's own cycle: fetch, decode,
execute.

| Theorem | From | To | It says |
|:--|:--|:--|:--|
| `enters` | `machine_run` | the program's first instruction | The program runs at privilege level 3. Its general registers, next address, stack pointer and `fs` base are those of its frame, and its x87, SSE and AVX registers are those that were saved last. Only the flags of arithmetic and the direction are its own, and interrupts are on. CR3 names its own tables. The next address and the `fs` base have to be below 2^47, as the contract of `machine_run` asks |
| `returns_after_call` | `system_call` | the kernel's next instruction after its call | The program's general registers, stack pointer, next address and flags are in its frame, and its x87, SSE and AVX registers in its area. The kernel has the registers that a call keeps and its stack back, and its own tables. The four data segments are null, and strings go forwards. Of the memory that the kernel's code may use, nothing else has changed but two notes |
| `returns_after_trap` | `trap` | the same | The same for exceptions and interrupts, with their number, error code and address. Here the second change is not a note, but the 8 bytes of the stack below what was pushed |

And what the processor does by itself:

- [`SyscallCycle.antt`](src/Stub/SyscallCycle.antt): a program's `syscall` leads to `system_call`, with the registers that it needs, unless the instruction before
  it was a load of `ss` (see the end of this page).
- [`Interrupted.antt`](src/Stub/Interrupted.antt) and [`Faults.antt`](src/Stub/Faults.antt): an interrupt, a page fault or another fault of a program leads through its gate to
  the kernel, with the five or six words on the kernel's stack. Debug traps, breakpoints, `into`, non-maskable interrupts, machine checks and double faults are left out.
- [`Gates.antt`](src/Stub/Gates.antt): each of the 48 entries leads to `trap` with its number.

For faults other than page faults these parts are proved, but not joined. [`Witness.antt`](src/Stub/Witness.antt) has a concrete state for which the
assumptions hold, so the theorems aren't empty.

[`Translation.antt`](src/Stub/Translation.antt) is about the page tables: an access of the kernel to memory from 1 GiB to 4 GiB finds that very address, and an
access of a program to it is refused, in the kernel's tables and in each program's, if memory holds the tables, whatever the processor has
cached from them.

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
- **The start.** `stub.S` sets up the control registers, the gates, the tables and the memory as `Ours`, `States`, `Segments`, `Wired` and `ValidArea` say.
  Nothing proves that. It runs once, and the tests would hardly pass otherwise.
- **The caller.** The frame lies in the kernel's writable memory, apart from the notes and the free part of the stack (`Call`), and at least 136 bytes of
  the stack are free. Interrupts are off in the kernel.
- **The processor** has XSAVE, and keeps the upper halves of AVX's registers in the usual place (`UsualPlaces`).
- **The program.** `HasRun` is the big one: that a program in user mode changes only the memory that its tables let it write is a statement about
  every instruction that a program can use, and it isn't proved here. So the contract of `machine_run` stays an axiom of the kernel's verdict. These theorems are
  about the same code, but don't replace it.

## Where to look

| Files in `src/Stub` | |
|:--|:--|
| `World`, `Step`, `Row` | What is assumed of the machine's answers, and how a row of instructions runs |
| `Listing`, `Gate` | The bytes of the built kernel, and the proof that each instruction decodes the same on Intel's and AMD's processors |
| `Simple`, `System`, `Iret`, `Saves`, `Arrive`, `Deliver` | A rule for each instruction, and for what the processor does by itself |
| `Enter`, `Leave`, `Back`, `Gates`, `Theorem` | The phases of each way |
| `Border`, `Chain`, `Ours`, `Witness` | The theorems, the setup of the processor that they need, and an example |

After a change of `gate.S`, build the kernel and run `tools/listing.py ../bazel-bin/kernel/kernel`, which lists the new bytes, and then `tools/make.sh`.

`src/Execution` and `src/Instructions` are Rattle's own library of rules for user code, changed for the kernel's privilege level. They
keep their copyright and [license](LICENSE-APACHE) (Apache-2.0), as each file says. The rest is GPL-3.0-only, like the kernel.

## What the work found

A program can set the trap flag and load `ss` right before a system call. The model allows a processor to hold the debug trap back until the
kernel's first instruction. There the stack pointer is still the program's, so the processor would write the trap's frame to an address
that the program chose, with the kernel's rights. CVE-2018-8897 was a hole of this kind in many systems. It showed here because the theorem about
`syscall` needed one assumption more than expected. Now debug traps,
non-maskable interrupts and double faults have a stack of their own, and `stub.S` goes on after such a debug trap. That part has no proof, and QEMU
doesn't hold the trap back, so no test has run it. The model's authors never saw it on the chips that they tested.

Non-maskable interrupts come at the same point, and QEMU can send them. [`nmi.py`](../tests/nmi.py) does so all the while a program makes system calls with
a stack pointer of zero. The kernel from before the change stopped after 9, 275 and 297 of them. Now some 150,000 in each run leave no trace.

As a check of the proofs, 22 bugs were planted in `gate.S`, such as a register saved in the wrong place, the wrong tables, or a missing part of the
vector registers. The proofs refused each of them. They follow the code closely, so
they would refuse some harmless changes as well.
