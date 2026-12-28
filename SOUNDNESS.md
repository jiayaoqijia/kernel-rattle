# What the proofs show

`bazel build //kernel` ends with exit status 0 only if Rattle has checked a proof about the kernel. This page says what the
proof claims, what it rests on, and what it leaves open.

## The claim

The verdict is *conditional*: the program keeps its contracts and has no undefined behaviour, if the foreign functions of
[`machine.rt`](kernel/src/machine.rt) keep theirs. The build prints these twelve contracts as axioms and writes them to
`bazel-bin/kernel/kernel.verdict.axioms`.

From that follows, for any programs that are loaded and whatever they do:

1. **Isolation.** Each call of `machine_run` meets its `requires`, so the program's page tables are `Confined`: every present
   entry leads to a table of the kernel's making or to a frame of the programs' memory, except three entries for the kernel's
   own memory, which lack the flag that user mode needs. The kernel passes the tables as a shared reference, so they don't change
   while the program runs. `Owned` says that every open page is the one that the kernel noted for its frame, so no frame is open
   twice. Both together give `Apart`: after the run, every other program sees the same bytes with the same rights. `step` says the
   same of a whole turn (`Others`), with the answer to the call, page faults, a `fork`, an `execve` and the end of the program. The
   proofs are `confined`, `leads-own` and `ran-apart` in [`Tables.antt`](kernel/proofs/Tables.antt), and
   `programs-step-returns-clause-apart` in [`Programs.antt`](kernel/proofs/Programs.antt).
2. **A copy is exact.** `Copied` in [`Paging.antt`](kernel/specs/Paging.antt) and `DoesFork` in
   [`Programs.antt`](kernel/specs/Programs.antt): after `fork`, the new program has every byte and every right of the old one, the
   same registers but for `rax` and the stack that it asked for, and the same descriptors.
3. **Loading is faithful.** `Planned` and `Loaded` in [`Program.antt`](kernel/specs/Program.antt) are about every loadable segment,
   and `Arranged` about the number, the addresses and the texts of the arguments and of the environment.
4. **Calls on descriptors and memory are exact.** `DoesRead`, `DoesWrite`, `DoesSeek`, `DoesClose`, `DoesDouble`, `DoesDoubleTo`
   and `DoesPipe` in [`Descriptors.antt`](kernel/specs/Descriptors.antt), `DoesMap`, `DoesUnmap`, `DoesGuard`, `DoesAdvise` and
   `DoesStretch` in [`Memory.antt`](kernel/specs/Memory.antt) give the state after the call in terms of the state before it.
   `DoesOpen` and `DoesRename` in [`Naming.antt`](kernel/specs/Naming.antt), `DoesList` in
   [`Listing.antt`](kernel/specs/Listing.antt), and `DoesMakeFolder` and `DoesRemove` in [`Files.antt`](kernel/specs/Files.antt)
   do so for names. `DoesExecute` says which file `execve` means, also for a `#!` text, and that the words on the new stack are the
   ones that the program had in its memory. [`Table.antt`](kernel/specs/Table.antt) joins all of these to the numbers of the calls
   and to the registers, so a wrong number or two arguments in the wrong order would be refused.
5. **Files keep apart.** `Kept` in [`Files.antt`](kernel/specs/Files.antt): no two rooms of the store overlap. A file that grows and
   moves holds the same bytes, and so does every other one (`Rewritten`, `Held`). Only a file that has no name and that nobody has
   open loses its room (`Cleared`).
6. **No answer is missing.** Every function that answers a call is total: it neither panics nor loops, for any registers and any
   memory. So nothing that a program passes stops the kernel.
7. **Pipes keep the order.** `DoesPull` and `DoesPush` in [`Pipes.antt`](kernel/specs/Pipes.antt) take bytes from the front of what
   a pipe holds, and put new ones behind it. A program waits only if the pipe is empty or full and somebody has its other end.
8. **Turns come round, and programs end properly.** `Next` names the next live program in the circle. `DoesWait` reports only a
   program that ended and that the caller made, and waits only if there is one that is still live. `Sound` says that a place
   without a live program has no memory.
9. **No memory is lost.** `NoneLost` says that each frame is free or belongs to an open page.
10. **The disk writes only to the buffer.** Each request is the one that `Request` in [`Disk.antt`](kernel/specs/Disk.antt)
    describes. A file that a program opens under `/disk/` `Holds` the bytes that the disk has (`DoesBring`), and `keep` gives true
    only if every changed file is on it again, both in terms of the definition of reading of fatfs-rattle.

## What it rests on

- **The assembly.** [`stub.S`](stub/stub.S) has no proof. [`gate.S`](stub/gate.S), which enters a program and comes back, has one of its own: [`machine`](machine/README.md)
  proves what it does against Rattle's formal model of the x86-64 processor, and says what that rests on. It doesn't replace the axiom about `machine_run`,
  because nothing proves that a processor in user mode changes only the memory that the program's tables let it write. For single accesses to the
  kernel's memory the refusal is proved, but not for every instruction that a program can use.
- **The addresses.** `Confined` has the addresses of the tables and of the memory as numbers, and `stub.S` has the same
  numbers. It stops the machine if it gets other slices than the ones that it gave.
- **The devices.** Nothing proves that the timer interrupts a program that loops, or that the disk stores what it is given. The
  contract of `machine_disk` is only about memory. `Holds` is about the copy of the disk that the kernel has in memory: that the
  disk itself has the same bytes is what the tests check, through Linux.
- **The compiler and the link.** With foreign code, Rattle's verdict is about the program in its compiler's intermediate
  language. The backend that made the machine code is a proved one, but its theorem doesn't cover this link. The stub also stands
  in for the parts of libc and Linux that the runtime uses as it starts.
- **AnTT, Rattle's front end and QEMU**, and the processor and system below them.

## What it leaves open

- Whether the specification of a call is what Linux does. That is tested, and the README lists where they differ on purpose.
- The calls without a specification of their own: `stat` and its like, `fcntl`, `ioctl`, `poll`, `chmod`, the clocks, `sysinfo`,
  `uname`, `getrandom`, and what a signal's function finds on its stack. For these the contracts say that the kernel stays sound, that
  only the program itself changes, and that no other program's memory does.
- That a file of the table has a name of its own. The kernel looks for a name before it makes one, but no theorem says that there are
  never two.
- That the output archive holds the files that the programs made.
- What is shown on the terminal, and in which order. What is typed is covered: a program reads it once, in order.
- The contracts allow a refusal in places: a call may say that there is no room or no memory.
- No theorem says that a program ends, or when it has its turn in seconds. Programs can wait for each other for ever, as on Linux. If
  all do, the kernel says so and ends.
- What programs can learn of each other through the files and pipes that they share, through signals, or through when memory
  runs out. Isolation is about memory.
- Time, stack use, timing attacks and speculative execution.

## Check it yourself

- `grep -rn "unsafe" kernel/src` finds only the `extern` block. There is no `proved = False`, `unproved` or axiom of our own in
  `kernel/BUILD.bazel` but `kernel::machine::*`.
- Break something, such as the flags in `flags` or the clearing in `fill`, and run `bazel run //kernel:kernel.dev`.
