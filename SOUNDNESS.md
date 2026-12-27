# What the proofs show

`bazel build //kernel` ends with exit status 0 only if Rattle has checked a proof about the kernel. This page says what the
proof claims, what it rests on, and what it leaves open.

## The claim

The verdict is *conditional*: the program keeps its contracts and has no undefined behaviour, if the foreign functions of
[`machine.rt`](kernel/src/machine.rt) keep theirs. The build prints these six contracts as axioms and writes them to
`bazel-bin/kernel/kernel.verdict.axioms`.

From that follows, for any program that is loaded and whatever it does:

1. **Isolation.** Each call of `machine_run` meets its `requires`, so the page tables are `Confined`: every present entry
   leads to a table of the kernel's making or to one of the program's own pages, except the root's first entry, which lacks
   the flag that user mode needs. The kernel passes the tables as a shared reference, so they don't change while the program
   runs. The proof is `confined` in [`Paging.antt`](kernel/proofs/Paging.antt), used by `main-machine_run-requires` in
   [`Main.antt`](kernel/proofs/Main.antt).
2. **Each system call is exact.** `DoesRead`, `DoesWrite`, `DoesOpen`, `DoesClose`, `DoesMap`, `DoesUnmap` and `DoesAdvise`
   in [`Calls.antt`](kernel/specs/Calls.antt) give the state after the call in terms of the state before it. A write to one file
   leaves the contents and the name of every other file alone.
3. **No answer is missing.** `answer` is total: it neither panics nor loops, for any registers and any memory.
4. **Loading is faithful.** `Loaded` in [`Program.antt`](kernel/specs/Program.antt) is about every loadable segment.

## What it rests on

- **The assembly.** [`stub.S`](stub/stub.S) has no proof. In particular, nothing proves that a processor in user mode behaves as
  `machine_run` says. Rattle comes with a formal model of the x86-64 processor, with paging and privilege levels, against
  which this could be proved. That is future work.
- **The addresses.** `Confined` has the addresses of the tables and of the memory as numbers, and `stub.S` has the same
  numbers. It stops the machine if it gets other slices than the ones that it gave.
- **The compiler and the link.** With foreign code, Rattle's verdict is about the program in its compiler's intermediate
  language. The backend that made the machine code is a proved one, but its theorem doesn't cover this link. The stub also stands in for
  the parts of libc and Linux that the runtime uses as it starts.
- **AnTT, Rattle's front end and QEMU**, and the processor and system below them.

## What it leaves open

- Whether the specification of a call is what Linux does. That is tested, and the README lists where they differ on purpose.
- The calls without a specification of their own: `fstat`, `getrlimit`, `sysinfo`, `clock_gettime`, `rt_sigaction` and
  `rt_sigprocmask`. For these the contracts say that the kernel stays sound.
- How the arguments lie on the program's stack, and that the output archive holds the files. Only tests cover both.
- The first contracts allow a refusal in places: `openat` may give any error, and `mmap` may say that there is no memory.
- Time, stack use, timing attacks and speculative execution.

## Check it yourself

- `grep -rn "unsafe" kernel/src` finds only the `extern` block. There is no `proved = False`, `unproved` or axiom of our own in
  `kernel/BUILD.bazel` but `kernel::machine::*`.
- Break something, such as the flags in `leaf` or the clearing in `map`, and run `bazel run //kernel:kernel.dev`.
