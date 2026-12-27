# What the proofs show

`bazel build //kernel` ends with exit status 0 only if Rattle has checked a proof about the kernel. This page says what the
proof claims, what it rests on, and what it leaves open.

## The claim

The verdict is *conditional*: the program keeps its contracts and has no undefined behaviour, if the foreign functions of
[`machine.rt`](kernel/src/machine.rt) keep theirs. The build prints these eight contracts as axioms and writes them to
`bazel-bin/kernel/kernel.verdict.axioms`.

From that follows, for any programs that are loaded and whatever they do:

1. **Isolation.** Each call of `machine_run` meets its `requires`, so the program's page tables are `Confined`: every present
   entry leads to a table of the kernel's making or to a frame of the programs' memory, except the root's first entry, which
   lacks the flag that user mode needs. The kernel passes the tables as a shared reference, so they don't change while the
   program runs. `Owned` says that every open page is the one that the kernel noted for its frame, so no frame is open twice.
   Both together give `Apart`: after the turn of one program, every other one sees the same bytes with the same rights. The
   proofs are `confined`, `leads-own` and `ran-apart` in [`Tables.antt`](kernel/proofs/Tables.antt), and
   `programs-step-returns-clause-apart` in [`Programs.antt`](kernel/proofs/Programs.antt). `step` covers the run, the answer to
   the call, page faults, and the end of the program.
2. **Each system call is exact.** `DoesRead`, `DoesWrite`, `DoesOpen`, `DoesClose`, `DoesMap`, `DoesUnmap` and `DoesAdvise`
   in [`Calls.antt`](kernel/specs/Calls.antt) give the state after the call in terms of the state before it. A write to one file
   leaves the contents and the name of every other file alone.
3. **No answer is missing.** `serve` is total: it neither panics nor loops, for any registers and any memory.
4. **Loading is faithful.** `Loaded` in [`Program.antt`](kernel/specs/Program.antt) is about every loadable segment.
5. **Pipes keep the order.** `DoesPull` and `DoesPush` in [`Pipes.antt`](kernel/specs/Pipes.antt) take bytes from the front of what
   a pipe holds, and put new ones behind it.
6. **Turns come round.** `Next` in [`Programs.antt`](kernel/specs/Programs.antt) names the next live program in the circle. A
   program can have to wait only if `Blocked` holds, and the lemma `awake` shows that then some other live one doesn't have to.
7. **No memory is lost.** `NoneLost` says that each frame is free or belongs to an open page. When a program ends, all of its
   pages are closed, so all of its frames are free again.
8. **The disk writes only to the buffer.** Each request is the one that `Request` in [`Disk.antt`](kernel/specs/Disk.antt)
   describes. `keep` gives true only if every file that belongs on the disk `Holds` its bytes, in terms of the definition of
   reading of fatfs-rattle.

## What it rests on

- **The assembly.** [`stub.S`](stub/stub.S) has no proof. In particular, nothing proves that a processor in user mode behaves as
  `machine_run` says. Rattle comes with a formal model of the x86-64 processor, with paging and privilege levels, against
  which this could be proved. That is future work.
- **The addresses.** `Confined` has the addresses of the tables and of the memory as numbers, and `stub.S` has the same
  numbers. It stops the machine if it gets other slices than the ones that it gave.
- **The devices.** Nothing proves that the timer interrupts a program that loops, or that the disk stores what it is given. The
  contract of `machine_disk` is only about memory. `Holds` is about the copy of the disk that the kernel has in memory: that the
  disk itself has the same bytes is what the tests check, through Linux.
- **The compiler and the link.** With foreign code, Rattle's verdict is about the program in its compiler's intermediate
  language. The backend that made the machine code is a proved one, but its theorem doesn't cover this link. The stub also stands in for
  the parts of libc and Linux that the runtime uses as it starts.
- **AnTT, Rattle's front end and QEMU**, and the processor and system below them.

## What it leaves open

- Whether the specification of a call is what Linux does. That is tested, and the README lists where they differ on purpose.
- The calls without a specification of their own: `fstat`, `getrlimit`, `sysinfo`, `clock_gettime`, `rt_sigaction` and
  `rt_sigprocmask`. For these the contracts say that the kernel stays sound.
- How the arguments lie on the program's stack, that the output archive holds the files, and that a file under `/disk/` is
  opened with the bytes that the disk has. Only tests cover these.
- The contracts allow a refusal in places: `openat` may give any error, and `mmap` may say that there is no memory.
- `awake` is a lemma about the kernel's state. No theorem says that a program ends, or when it has its turn in seconds.
- What programs can learn of each other through the files that they share, or through when memory runs out.
- Time, stack use, timing attacks and speculative execution.

## Check it yourself

- `grep -rn "unsafe" kernel/src` finds only the `extern` block. There is no `proved = False`, `unproved` or axiom of our own in
  `kernel/BUILD.bazel` but `kernel::machine::*`.
- Break something, such as the flags in `flags` or the clearing in `fill`, and run `bazel run //kernel:kernel.dev`.
