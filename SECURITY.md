# Security

**Don't use this in production.** It is a research project, nobody has audited it, and only the newest commit on `main`
gets fixes. Don't rely on it to contain a hostile program.

## Report a bug

Please report security bugs [privately on
GitHub](https://github.com/jiayaoqijia/kernel-rattle/security/advisories/new), and not in a public issue. Say which commit
you used, and give the program that shows the bug.

These count as security bugs:

- A program that reads or changes the kernel's memory or a page that isn't its own, reaches a device, or stops the
  kernel in another way than by ending.
- A contract in `kernel/src/machine.rt` that the assembly or the processor doesn't keep.
- A contract that is proved but says the wrong thing or too little.

These are known, so they need no report: all programs have the same user, so one may end another by a signal, change the files
of another, or use up the memory. A program can loop forever, and nothing is done against timing or speculation.

Bugs in the compiler, the proof checker or the standard library belong to
[Rattle](https://github.com/anthropics/rattle).
