<p align="center">
  <img src="docs/logo.svg" width="112" alt="" />
</p>

<h1 align="center">kernel-rattle</h1>

<p align="center">
  <strong>A small x86-64 kernel that runs Linux's shell and tools unchanged, with machine-checked proofs.</strong>
  <br />
  Written from scratch in <a href="https://github.com/anthropics/rattle">Rattle</a>. It boots in QEMU.
</p>

<p align="center">
  <a href="#what-is-proved"><img src="https://img.shields.io/badge/proofs-machine--checked-brightgreen" alt="proofs: machine-checked" /></a>
  <img src="https://img.shields.io/badge/open%20goals-none-brightgreen" alt="open goals: none" />
  <a href="#what-is-assumed"><img src="https://img.shields.io/badge/assumes-12%20hardware%20contracts-yellow" alt="assumes: 12 hardware contracts" /></a>
  <a href="#tests"><img src="https://img.shields.io/badge/ways%20to%20break%20out-89%20tried%2C%20none%20works-blue" alt="ways to break out: 89 tried, none works" /></a>
  <a href="SECURITY.md"><img src="https://img.shields.io/badge/status-research%2C%20unaudited-orange" alt="status: research, unaudited" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0-a42e2b?logo=gnu&amp;logoColor=white" alt="license: GPL-3.0" /></a>
</p>

<p align="center">
  <a href="#quickstart">Quickstart</a> &middot;
  <a href="#what-is-proved">What is proved</a> &middot;
  <a href="#what-is-assumed">What is assumed</a> &middot;
  <a href="#design">Design</a> &middot;
  <a href="#system-calls">System calls</a> &middot;
  <a href="#tests">Tests</a> &middot;
  <a href="#limits">Limits</a>
</p>

---

> [!WARNING]
> **This is a research project, not a replacement for Linux, and it isn't ready for production.** Rattle is itself a
> research preview, and nobody has audited this code. The kernel has run in an emulator only, never on a real machine.

The kernel runs static Linux executables in user mode, up to sixteen at a time, each in memory of its own. They start other
programs, talk through pipes, send each other signals, and work with files and folders, also on a FAT disk. Ubuntu's `busybox` and
`bash` run on it **unchanged**, byte for byte the same file, and so do C programs built with glibc or musl.

```console
$ ./shell.sh
~ # uname -a
Linux rattle 6.18.0-rattle #1 kernel-rattle x86_64 GNU/Linux
~ # seq 100000 | sort -rn | head -2 | tee top; ls -l top
100000
99999
-rw-r--r--    1 root     0               13 Jan  1  1970 top
~ # for i in 1 2 3; do (sleep 1; echo "job $i") & done; wait
job 1
job 2
job 3
```

> [!IMPORTANT]
> **Proved, if the hardware contracts hold:**
> **Isolation:** whatever a program does, and whatever the kernel does for it, every other program sees the same memory as
> before, with the same rights. No program reaches the kernel.
> **Programs:** `fork` gives the new program an exact copy of the memory, the registers and the descriptors. `execve` puts each
> segment of the file in its place, and each argument where the program looks for it. `wait4` reports a program that really ended.
> **Files and pipes:** `open`, `read`, `write`, `lseek`, `rename`, `mkdir`, `unlink`, `getdents64`, `dup`, `pipe` and the calls on
> memory do what a written specification says. A write changes no other file, and a pipe gives every byte once, in order.
> **No surprises:** no system call panics or runs forever, whatever the program passes, and no memory is ever lost.
> **The border, proved separately:** what the 144 instructions do that enter a program and come back, in
> [`gate.S`](stub/gate.S), against a formal model of the x86-64 processor and down to their bytes. The program's general and
> vector registers are saved and restored, it runs only in user mode and on its own tables, and the kernel comes back with its own. See [`machine`](machine/README.md).
> **Assumed, not proved:** the other 460 instructions of assembly, which start the processor and reach the devices, and that a
> program in user mode changes only the memory that its tables let it write. The twelve contracts of the assembly are axioms of the verdict.
> **Trusted as in every Rattle program that calls foreign code:** the compiler's backend and the link, since such a
> verdict is about the program before machine code.
> **Only tested:** that the specification of a system call is what Linux does, that the timer comes, and that the disk
> keeps what it was given.

## Quickstart

You need x86-64 Linux with AVX2, gcc, binutils, QEMU (`qemu-system-x86`), and
[Bazelisk](https://bazel.build/install/bazelisk), installed as `bazel`. Rattle has no binary release, so build its compiler
from source first. That takes four to six hours, needs 32 GiB of memory, and has to be done once. Rattle's
[README](https://github.com/anthropics/rattle/blob/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/README.md#building-from-source)
says more.

```bash
# Rattle, at the commit that this repository is proved with
git clone https://github.com/anthropics/rattle.git
git -C rattle checkout 3237c1496
(cd rattle/antt && rustup target add x86_64-unknown-linux-musl)
(cd rattle/rattle && ./bootstrap.sh)
```

Then get this repository beside it, check every proof, and start a shell on the kernel. It takes a static `busybox`, such as
the one of Ubuntu's package `busybox-static`:

```bash
git clone https://github.com/jiayaoqijia/kernel-rattle.git
cd kernel-rattle
bazel build //...                    # Checks the proofs, and prints the twelve contracts that the verdict assumes. The first time
                                     # it also checks the libraries for the processor's model

./shell.sh                           # A shell in this terminal. Ctrl-A and then x ends the machine
./shell.sh -c 'seq 5 | tac'          # One command
FOLDER=docs ./shell.sh -c 'ls -l'    # With a folder of yours
tests/run.sh                         # The tests
```

[`exec.sh`](exec.sh) runs single programs as if they ran on your machine: it packs them, each word that names a file, and the
standard input into an archive, boots the kernel with it, and writes back the files that the programs made. `'|'` joins a
program's output to the next one's input, and `'&'` runs two at the same time. `DISK=IMAGE` adds a disk with a FAT volume, under
`/disk/`. A program has to be a static executable.

```bash
gcc -static -o hello hello.c && ./exec.sh hello
DISK=stick.img ./shell.sh -c 'ls -l /disk; cp /etc/passwd /disk/copy; sync'
```

## What is proved

The verdict covers all of [`kernel/src`](kernel/src): about 6,300 lines of Rattle, with no `unsafe` block, no open goal and
nothing marked as unproved. The specifications are in [`kernel/specs`](kernel/specs), 2,100 lines. The proofs are 12,900. The
FAT file system comes from [fatfs-rattle](https://github.com/jiayaoqijia/fatfs-rattle), with proofs of its own.

| Part | What its contract says |
|:--|:--|
| [`paging.rt`](kernel/src/paging.rt) | No two pages share a frame, no frame is ever lost, and each program's tables lead only to its own frames, at every moment when it runs. A page gets its frame when it is first used, and no program sees a difference. A copy of a program's memory is exact (`Copied`) |
| [`programs.rt`](kernel/src/programs.rt) | A program's step leaves every other one alone (`Others`). `fork` is `DoesFork`, `execve` is `DoesExecute`, `wait4` is `DoesWait`, `kill` is `DoesKill`. A place without a live program has no page. The next turn goes to the next live program in the circle (`Next`) |
| [`program.rt`](kernel/src/program.rt) | After loading, each segment's bytes are the file's and then zeros, and its pages can be written or run only if its flags say so (`Loaded`). The arguments and the environment lie on the stack as Linux puts them (`Arranged`) |
| [`file_calls.rt`](kernel/src/file_calls.rt) | Calls on descriptors: `DoesRead`, `DoesWrite`, `DoesSeek`, `DoesClose`, `DoesDouble`, `DoesPipe` of [`Descriptors.antt`](kernel/specs/Descriptors.antt), and `DoesList`, the names in a folder, of [`Listing.antt`](kernel/specs/Listing.antt) |
| [`memory_calls.rt`](kernel/src/memory_calls.rt) | Calls about memory: `DoesMap`, `DoesUnmap`, `DoesGuard`, `DoesAdvise`, `DoesStretch` of [`Memory.antt`](kernel/specs/Memory.antt) |
| [`files.rt`](kernel/src/files.rt) | No two files overlap, also when they grow and move. A new file changes no other, and an archive's file has the name, size and bytes of its header |
| [`names.rt`](kernel/src/names.rt) | What a path with `.`, `..` and slashes means: `resolved` in [`Paths.antt`](kernel/specs/Paths.antt), ten lines |
| [`pipes.rt`](kernel/src/pipes.rt) | A pipe gives the bytes that went in, in their order, each once. A program waits only for a pipe that is empty or full and has somebody at its other end |
| [`name_calls.rt`](kernel/src/name_calls.rt) | Calls on names: `DoesOpen` and `DoesRename` of [`Naming.antt`](kernel/specs/Naming.antt), `DoesMakeFolder`, `DoesRemove` |
| [`calls.rt`](kernel/src/calls.rt) | Which number means which call, and which register has which argument: [`Table.antt`](kernel/specs/Table.antt). A number that the kernel doesn't know gives `ENOSYS` and changes nothing |
| [`terminal.rt`](kernel/src/terminal.rt) | What was typed is read once, in order. A line that was sent can't change any more |
| [`disk.rt`](kernel/src/disk.rt), [`volume.rt`](kernel/src/volume.rt) | Each request to the disk names just the one buffer meant for it. A file that is opened there has the disk's bytes (`DoesBring`), and `keep` says yes only if each file on the disk `Holds` its bytes |

Isolation is one line of [`Paging.antt`](kernel/specs/Paging.antt):

```
Apart who tables user after_tables after_user =
    (w : ℕ) → w < 16 → w ≢ who → Same w tables user after_tables after_user
```

`Same` compares what program `w` sees, all 2³⁰ bytes that it can have and what it may do with each page.
[SOUNDNESS.md](SOUNDNESS.md) has the details, and what the proofs leave open.

## What is assumed

Rattle can't express instructions such as `iretq` or a load of `cr3`, so [`stub.S`](stub/stub.S) and [`gate.S`](stub/gate.S) have them. The rest of the
kernel sees twelve functions with contracts, in [`machine.rt`](kernel/src/machine.rt). The one that matters most:

```rattle
/// Runs program `who` in user mode under its page tables, until it makes a system call, causes an exception,
/// or has used up its turn.
pub safe fn machine_run(frame: &mut Frame, tables: &[u64], who: usize, user: &mut [u8], fresh: bool)
    requires {
        (who < 16) × specs.Confined who (length user.old / 4096) tables.now × (frame.old.next < 140737488355328)
        × (frame.old.base < 140737488355328)
    }
    ensures {
        (a : ℕ) → (specs.MayWrite who tables.now (a / 4096) → ⊥) → specs.at user.new a ≡ specs.at user.old a
    };
```

In words: if the program's page tables lead only to frames of the programs' memory, then the program changes only frames that
they let it write. `Confined` and `MayWrite` follow the processor's walk through the four levels of tables. The kernel has to
prove the first before every run, and nothing else in the kernel can start a program.

A false contract would void the proofs, so please read them. The tests did find one mistake in the assembly while it was
written: the table of I/O ports was open, and a program could have used some of them.

## Design

```mermaid
flowchart TB
    p["Linux programs, unchanged:<br/>shell, tools, C programs<br/>(user mode)"]
    s["gate.S: 144 instructions<br/>enter a program and come back"]
    h["stub.S: 460 instructions<br/>of assembly: boot, clock, devices"]
    subgraph k["kernel in Rattle: proved"]
        m["programs: turns,<br/>fork, exec, wait, signals"] --> c["system calls"]
        m --> g["page tables<br/>and frames"]
        m --> l["ELF loader"]
        c --> i["pipes"]
        c --> t["terminal"]
        c --> f["files and folders"]
        c --> g
        l --> g
        f --> v["FAT file system<br/>(fatfs-rattle)"]
        v --> d["disk driver"]
    end
    p -->|"system call, exception<br/>or timer"| s
    s --> m
    m -->|"run, if the tables<br/>are confined"| s
    s -->|"iretq"| p
    d -->|"request"| h
    classDef proved fill:#d3f9d8,stroke:#2b8a3e,color:#1b1b1b
    classDef trusted fill:#fff3bf,stroke:#e67700,color:#1b1b1b
    class m,c,f,g,l,i,v,d,t proved
    class s proved
    class h trusted
```

**The kernel is an ordinary Rattle program.** It calls `machine_run`, gets back a frame of registers, answers, and picks who
runs next. The timer interrupts programs only, and the kernel just while it rests. So there is no code that runs at an unknown
moment, and the proofs are about a plain loop.

**Memory on first use.** Each program has the first GiB of addresses, where Linux's programs expect to lie, and the kernel is above. A
page is closed, or promised, or open. `mmap`, `brk` and the loader only promise pages. When the program or a system call first
touches one, the kernel gives it a frame full of zeros. For every frame the kernel notes the one page that has it, and
isolation follows from that note. `fork` copies the pages that are open.

```mermaid
flowchart LR
    a["program 1:<br/>its own tables"] --> f1["frame 7"]
    a --> f2["frame 3"]
    b["program 2:<br/>its own tables"] --> f3["frame 4"]
    b -.->|"promised"| z["no frame yet:<br/>reads as zeros"]
    n["note for each frame:<br/>which page has it"] -.- f1
    n -.- f2
    n -.- f3
    classDef yes fill:#d3f9d8,stroke:#2b8a3e,color:#1b1b1b
    classDef note fill:#e7f5ff,stroke:#1971c2,color:#1b1b1b
    class f1,f2,f3 yes
    class n,z note
```

**Turns of about 10 ms.** A program whose call has no answer yet, such as a read from an empty pipe or a `wait4`, gives its turn
away, and its call is tried again at its next one. When none can go on, the kernel rests until the timer or the terminal has
something. If nothing can ever come, it says so and ends.

**Things that are open are shared.** A descriptor leads to an open thing, as on Linux: after `fork` or `dup` two descriptors share
one place in the file. Nothing counts how many do. The kernel looks when it has to know, so no count can be wrong.

**Files grow in one piece.** A file is one room in the store. When it needs more, it moves to a gap that is twice as large.
`resize` proves that every file holds the same bytes afterwards.

**The disk in memory.** The kernel reads the whole disk as it starts, and knows all names. When a program uses a file under
`/disk/`, the file is copied to the store, and it is like any other from then on. `sync`, `fsync` and the end of all programs
write the changed files back. New folders, removals and new names go to the disk at once.

**How it links.** Rattle joins a program to an *image* that the system's linker makes. Here that image is the assembly with a
[linker script](stub/kernel.ld), without libc, so the result is a kernel that QEMU starts directly (`-kernel`, by the PVH
entry). The few functions that Rattle's runtime expects of libc and Linux as it starts are in the stub too.

## System calls

About 130 numbers have an answer. The table has the ones that matter, with where they differ from Linux.

| Calls | Answer |
|:--|:--|
| `read`, `write`, `pread64`, `pwrite64`, `readv`, `writev`, `lseek` | As on Linux, for files, pipes, the terminal, `/dev/null` and `/dev/zero`. `readv` and `writev` may do only the first part, which is allowed |
| `open`, `openat`, `creat`, `close`, `dup`, `dup2`, `dup3`, `fcntl`, `pipe`, `pipe2` | As on Linux. 32 descriptors for each program. Locks are always free |
| `stat`, `lstat`, `fstat`, `newfstatat`, `access`, `getdents64`, `getcwd`, `chdir`, `mkdir`, `rmdir`, `unlink`, `rename`, `truncate`, `chmod` | As on Linux, without links, owners and times. `..` goes up in the text of the path |
| `fork`, `vfork`, `clone`, `execve`, `wait4`, `exit`, `getpid`, `getppid` | Separate programs only, no threads. `execve` knows `#!`. Sixteen programs at most |
| `kill`, `rt_sigaction`, `rt_sigprocmask`, `rt_sigreturn`, `rt_sigsuspend`, `pause` | Signals with handlers, masks, `SA_RESTART` and so on. An exception ends the program even if it has a handler for it. No job control |
| `mmap`, `munmap`, `mprotect`, `madvise`, `brk` | Private, anonymous memory. Memory that may not be used at all can still be read |
| `poll`, `ppoll`, `nanosleep`, `clock_gettime`, `gettimeofday` | As on Linux. `select` is missing |
| `ioctl` | The settings and the size of the terminal |
| any other | `ENOSYS` |

## Tests

`tests/run.sh` runs all but the last one. All results are from QEMU 8.2 without KVM, on 2026-12-28.

| Test | Result |
|:--|:--|
| [`shell.sh`](tests/shell.sh) and [`bash.sh`](tests/bash.sh): scripts that use some 100 of the tools of Ubuntu's `busybox`, and one for `bash`, on Linux and here | The same output, errors, status and files |
| [`ordinary.sh`](tests/ordinary.sh): a C program that uses much of its library, built with glibc and with musl, for fixed addresses and for any | All four say the same as on Linux |
| [`terminal.py`](tests/terminal.py): somebody types into the shell, corrects a line, and stops a loop with Ctrl-C | As it should be |
| [`hostile.sh`](tests/hostile.sh): a program that tries 89 ways to break out, such as reading the kernel, writing the page tables, stopping the timer, privileged instructions, signals that return into the kernel, and system calls with the kernel's addresses | Each ends as it should |
| [`random.sh`](tests/random.sh): programs that make thousands of system calls with random arguments, beside one that watches its own memory | 100 rounds: the kernel answers all, and the watcher sees nothing |
| [`several.sh`](tests/several.sh): groups of up to eight programs that check their registers and memory while the timer interrupts them, look for each other's bytes in new memory, and use up all memory | 11 groups, nothing seen, and only the greedy ones end |
| [`compare.sh`](tests/compare.sh) and [`pipes.sh`](tests/pipes.sh): Rattle's `hello`, `cat`, `head`, `quadratic` and the zlib example's programs, alone and in pipelines of up to eight | Same output and status in all 28 runs and 11 pipelines |
| [`disk.sh`](tests/disk.sh): programs and the shell copy, move and remove files on FAT12, FAT16 and FAT32 volumes. Then Linux checks the volume, mounts it and compares | 124 runs: the same files as on Linux, and nothing found by `fsck.fat` |
| [`nmi.py`](tests/nmi.py): non-maskable interrupts all the while a program makes system calls with a stack pointer that nothing may use | Some 150,000, and nobody notices |
| [`gate.py`](tests/gate.py): the bytes and addresses of `gate.S` in the built kernel | The ones that the proofs are about |
| 79 bugs planted in the kernel, and 22 in `gate.S`, one at a time | The provers refused each |

## Limits

- One processor, and sixteen programs at a time. All of them together have 1 GiB of memory.
- QEMU only. There is no network. The terminal is a serial line.
- Programs have to be static. There are no threads, so programs in Go don't run. There is no `select`, no mapping of files, and
  no job control.
- All programs have the same user, who may do everything. Files have no owner and no times.
- Files live in memory. There can be 512 with the folders, and a name can have 200 bytes. Changes under `/disk/` reach the disk with
  `sync` or when all programs have ended, so a crash before that loses them.
- The disk has to be a virtio one with the old interface, and small enough for the kernel's heap, a quarter of the memory
  above 1.1 GiB.
- If no memory is left, the program that asks for more ends, even if another one has most of it.
- A buffer has to be the program's as a whole: where Linux copies a part and then stops, this kernel gives `EFAULT` and
  changes nothing.
- Nothing is proved about time, about what a program can learn from timing, or about the processor's speculation.
- The proofs about `gate.S` are about a model of the processor, one instruction after the other. [`machine`](machine/README.md) lists what they rest on.

## License

[GPL-3.0-only](LICENSE). No code comes from Linux or another kernel. [THIRD_PARTY.md](THIRD_PARTY.md) has the rest.
