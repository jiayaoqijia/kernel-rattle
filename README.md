<p align="center">
  <img src="docs/logo.svg" width="112" alt="" />
</p>

<h1 align="center">kernel-rattle</h1>

<p align="center">
  <strong>A small x86-64 kernel that runs a Linux program in user mode, with machine-checked proofs.</strong>
  <br />
  Written from scratch in <a href="https://github.com/anthropics/rattle">Rattle</a>. It boots in QEMU.
</p>

<p align="center">
  <a href="#what-is-proved"><img src="https://img.shields.io/badge/proofs-machine--checked-brightgreen" alt="proofs: machine-checked" /></a>
  <img src="https://img.shields.io/badge/open%20goals-none-brightgreen" alt="open goals: none" />
  <a href="#what-is-assumed"><img src="https://img.shields.io/badge/assumes-6%20hardware%20contracts-yellow" alt="assumes: 6 hardware contracts" /></a>
  <a href="#tests"><img src="https://img.shields.io/badge/ways%20to%20break%20out-48%20tried%2C%20none%20works-blue" alt="ways to break out: 48 tried, none works" /></a>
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

The kernel loads one static Linux executable, runs it in user mode under page tables of its own, and answers its system
calls. Programs that Rattle built and proved for Linux run on it **unchanged**, byte for byte the same file.

> [!IMPORTANT]
> **Proved, if the hardware contracts hold:** whenever the program runs, its page tables lead only to its own window of
> memory, so it can't reach the kernel or the tables themselves. `read`, `write`, `openat`, `close`, `mmap`, `munmap` and `madvise` do
> what a short specification says, to exactly the files, bytes and pages that it names. A loaded program is in memory as
> its ELF file describes it. No system call panics or runs forever, whatever the program passes.
> **Assumed, not proved:** the 381 lines of assembly that start the processor, enter and leave user mode and reach the
> devices. Their contracts are axioms of the verdict.
> **Trusted as in every Rattle program that calls foreign code:** the compiler's backend and the link, since such a
> verdict is about the program before machine code.
> **Only tested:** that the specification of a system call is what Linux does.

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

Then get this repository beside it, check every proof, and run a program on the kernel:

```bash
git clone https://github.com/jiayaoqijia/kernel-rattle.git
cd kernel-rattle
bazel build //...                    # Checks the proofs, and prints the six contracts that the verdict assumes

(cd ../rattle/rattle && bazel build //tests/programs/cat)
echo "hello from a proved kernel" | ./exec.sh ../rattle/rattle/bazel-bin/tests/programs/cat/cat
tests/run.sh                         # The tests
```

[`exec.sh`](exec.sh) runs a program as if it ran on your machine: it packs the program, each argument that names a file, and
the standard input into an archive, boots the kernel with it, and writes back the files that the program made. The
program has to be a static, position-independent executable, as Rattle's are.

## What is proved

The verdict covers all of [`kernel/src`](kernel/src): about 1,050 lines of Rattle, with no `unsafe` block, no open goal and
nothing marked as unproved. The specifications are in [`kernel/specs`](kernel/specs), 240 lines.

| Part | What its contract says |
|:--|:--|
| [`paging.rt`](kernel/src/paging.rt) | The tables lead only to the program's own pages (`Confined`), at every moment when the program runs. Opening and closing pages changes the entries of those pages and no other |
| [`program.rt`](kernel/src/program.rt) | After loading, each segment's bytes are the file's and then zeros, and its pages can be written or run only if its flags say so (`Loaded`) |
| [`files.rt`](kernel/src/files.rt) | Every file lies in the archive or in a room of its own. A new file changes no other file |
| [`calls.rt`](kernel/src/calls.rt) | Each call does what `DoesRead`, `DoesWrite`, `DoesOpen`, `DoesClose`, `DoesMap`, `DoesUnmap` or `DoesAdvise` of [`Calls.antt`](kernel/specs/Calls.antt) says, and changes only `rax` of the program's registers |
| [`main.rt`](kernel/src/main.rt) | All of this holds again each time the program runs |

For example, this is what `mmap` promises: pages that nobody had, all zeros, with the permissions that were asked for, and
every other page as it was.

```
(f : ℕ) × Free limit tables f count × (result ≡ 549755813888 + f * 4096)
× (after_user ≡ patch user (f * 4096) (replicate (count * 4096) 0))
× ((p : ℕ) → f ≤ p → p < f + count → entry after_tables p ≡ leaf p …)
× ((p : ℕ) → (p < f) ⊎ (f + count ≤ p) → entry after_tables p ≡ entry tables p)
```

[SOUNDNESS.md](SOUNDNESS.md) has the details, and what the proofs leave open.

## What is assumed

Rattle can't express instructions such as `iretq` or a load of `cr3`, so [`stub.S`](stub/stub.S) has them. The rest of the
kernel sees six functions with contracts, in [`machine.rt`](kernel/src/machine.rt). The one that matters most:

```rattle
/// Runs the program in user mode under these page tables, until it makes a system call or causes an exception.
pub safe fn machine_run(frame: &mut Frame, tables: &[u64], user: &mut [u8])
    requires { specs.Confined (length user.old / 4096) tables.now × (frame.old.next < 140737488355328) }
    ensures {
        (a : ℕ) → (specs.MayWrite tables.now (a / 4096) → ⊥) → specs.at user.new a ≡ specs.at user.old a
    };
```

In words: if the page tables lead only to the program's memory, then the program changes only pages that some entry lets it
write. `Confined` follows the processor's walk through the four levels of tables. The kernel has to prove it before every
run, and nothing else in the kernel can start the program.

A false contract would void the proofs, so please read them. The tests did find one mistake in the assembly while it was
written: the table of I/O ports was open, and a program could have used some of them.

## Design

```mermaid
flowchart TB
    p["Linux program, unchanged<br/>(user mode)"]
    s["stub.S: 381 lines of assembly<br/>boot, enter, leave, devices"]
    subgraph k["kernel in Rattle: proved"]
        m["main loop"] --> c["system calls"]
        c --> f["files"]
        c --> g["page tables"]
        m --> l["ELF loader"]
        l --> g
    end
    p -->|"system call<br/>or exception"| s
    s --> m
    m -->|"run, if the tables<br/>are confined"| s
    s -->|"iretq"| p
    classDef proved fill:#d3f9d8,stroke:#2b8a3e,color:#1b1b1b
    classDef trusted fill:#fff3bf,stroke:#e67700,color:#1b1b1b
    class m,c,f,g,l proved
    class s trusted
```

**The kernel is an ordinary Rattle program.** It calls `machine_run`, gets back a frame of registers, answers, and calls it
again. There is no interrupt handler in Rattle and no code that runs at an unknown moment, so the proofs are about a plain
loop.

**One window.** The program's memory is one range of addresses, up to 1 GiB, and page *p* of the window is page *p* of the
memory behind it. The upper levels of the tables never change. One word per page says whether the page is closed, and
otherwise whether the program may write to it or run it.

```mermaid
flowchart LR
    r["root"] -->|"entry 0"| ker["the kernel,<br/>closed to the program"]
    r -->|"entry 1"| a["table 1"] --> b["table 2"] --> t["tables 3 to 514:<br/>one word per page"]
    t --> u["the program's memory"]
    classDef no fill:#ffe3e3,stroke:#c92a2a,color:#1b1b1b
    classDef yes fill:#d3f9d8,stroke:#2b8a3e,color:#1b1b1b
    class ker no
    class u yes
```

**No heap.** The kernel has fixed tables of 32 files and 32 descriptors. The host gives it the files as a tar archive in
memory. New files go to eight rooms of equal size, and the host gets them as a tar archive when the program ends.

**How it links.** Rattle joins a program to an *image* that the system's linker makes. Here that image is the assembly with a
[linker script](stub/kernel.ld), without libc, so the result is a kernel that QEMU starts directly (`-kernel`, by the PVH
entry). The few functions that Rattle's runtime expects of libc and Linux as it starts are in the stub too.

## System calls

| Call | Answer |
|:--|:--|
| `read`, `write`, `close` | As on Linux, for files, the standard input and the two outputs |
| `openat` | By name, from the archive or new. An archive's file can be read or replaced, not changed in place |
| `fstat` | Mode and size |
| `mmap`, `munmap` | Private, anonymous memory at an address that the kernel chooses |
| `madvise` | "Don't need" clears the pages. Advice about huge pages is accepted and ignored |
| `rt_sigaction`, `rt_sigprocmask` | Accepted. No signal is ever sent, and an exception ends the program |
| `getrlimit`, `sysinfo`, `clock_gettime` | The stack's size, the memory, and the time since the start |
| `exit`, `exit_group` | End, with the status |
| any other | `ENOSYS` |

The proofs say exactly what the calls of the first two rows, `mmap`, `munmap` and `madvise` do. For the others they say
that the kernel stays sound and that only `rax` and the program's own memory change.

## Tests

`tests/run.sh` runs the first two. All results are from QEMU 8.2 without KVM, on 2026-12-27.

| Test | Result |
|:--|:--|
| [`hostile.sh`](tests/hostile.sh): a program that tries 48 ways to break out, such as reading the kernel, writing the page tables, running its stack, privileged instructions, and system calls with the kernel's addresses | Each ends as it should |
| [`compare.sh`](tests/compare.sh): Rattle's `hello`, `cat`, `head`, `quadratic` and the zlib example's programs, on Linux and here | Same output, status and files in all 28 runs |
| The FAT program of [fatfs-rattle](https://github.com/jiayaoqijia/fatfs-rattle), with random scripts of changes to a disk image | 24 scripts, 4,514 changes: the same answers and trees as Linux's own driver |
| 15 bugs planted in the kernel, one at a time | The prover refused each |

## Limits

- One program, one processor, no timer. A program that loops forever hangs the machine.
- QEMU only. There is no disk, no network and no keyboard. Output goes byte by byte, so files of hundreds of megabytes
  take minutes.
- A program sees no signals, threads, directories or processes, and can't be dynamically linked. Ones built on glibc or
  musl need `arch_prctl`, which is missing.
- A file that the program makes can be as large as an eighth of the memory set aside for files, and there can be eight.
- A buffer has to be the program's as a whole: where Linux copies a part and then stops, this kernel gives `EFAULT` and
  changes nothing.
- Nothing is proved about time, about what a program can learn from timing, or about the processor's speculation.

## License

[GPL-3.0-only](LICENSE). No code comes from Linux or another kernel. [THIRD_PARTY.md](THIRD_PARTY.md) has the rest.
