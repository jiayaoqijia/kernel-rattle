# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# The way into a program, and the ways back. `../machine` proves what this file does, against a model of the processor.
#
# The linker puts it at fixed addresses, code and data, so its bytes don't depend on the rest of the kernel. The jumps out of it
# are at its end.

.intel_syntax noprefix

# ../kernel/src/machine.rt has the same numbers.
.set PROGRAMS, 16
.set TABLES, 0x44000000             # Where the page tables of the programs lie, 515 for each
.set TREE, 515 * 4096
.set TABLE_WORDS, PROGRAMS * 515 * 512
.set USER, 0x1000000                # The programs' memory
.set USER_LENGTH, 0x3f000000

# Offsets into `Frame`.
.set at_rax, 0; .set at_rbx, 8; .set at_rcx, 16; .set at_rdx, 24; .set at_rsi, 32; .set at_rdi, 40; .set at_rbp, 48; .set at_rsp, 56
.set at_r8, 64; .set at_r9, 72; .set at_r10, 80; .set at_r11, 88; .set at_r12, 96; .set at_r13, 104; .set at_r14, 112; .set at_r15, 120
.set at_rip, 128; .set at_flags, 136; .set at_cause, 144; .set at_code, 152; .set at_address, 160
.set at_base, 168

.set USER_DATA, 0x18 + 3            # Segments, which `stub.S` defines
.set USER_CODE, 0x20 + 3
.set TURN, 11932                    # How far the timer counts for a turn: 10 ms of its 1193182 Hz

.section .gate, "ax", @progbits
.code64

# run(frame, tables, their length, who, user, its length, fresh): runs program `who` until it enters the kernel.
.globl machine_run
machine_run:
    cmp rsi, TABLES                 # The contract is about this memory, so stop at any other
    jne other
    cmp rdx, TABLE_WORDS
    jne other
    cmp rcx, PROGRAMS
    jae other
    cmp r8, USER
    jne other
    cmp r9, USER_LENGTH
    jne other
    cmp byte ptr [rsp + 8], 0       # A new turn: the timer starts again
    je 1f
    mov eax, 0x30
    out 0x43, al
    mov eax, TURN & 0xff
    out 0x40, al
    mov eax, TURN >> 8
    out 0x40, al
1:  imul eax, ecx, TREE
    add rsi, rax                    # The root of its tables
    shl ecx, 10
    add ecx, offset registers

    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov qword ptr [kernel_stack], rsp
    mov qword ptr [task + 4], rsp   # Where an exception in the program pushes
    mov qword ptr [frame], rdi
    mov qword ptr [saved], rcx
    mov byte ptr [in_program], 1
    mov eax, 7
    xor edx, edx
    xrstor [rcx]
    mov ecx, 0xc0000100             # Where `fs` begins
    mov eax, dword ptr [rdi + at_base]
    mov edx, dword ptr [rdi + at_base + 4]
    wrmsr
    mov cr3, rsi

    push USER_DATA
    push qword ptr [rdi + at_rsp]
    mov rax, qword ptr [rdi + at_flags]
    and eax, 0xcd5                  # Only what arithmetic sets, and the direction
    or eax, 0x202                   # and it can be interrupted
    push rax
    push USER_CODE
    push qword ptr [rdi + at_rip]
    mov rax, qword ptr [rdi + at_rax]
    mov rbx, qword ptr [rdi + at_rbx]
    mov rcx, qword ptr [rdi + at_rcx]
    mov rdx, qword ptr [rdi + at_rdx]
    mov rsi, qword ptr [rdi + at_rsi]
    mov rbp, qword ptr [rdi + at_rbp]
    mov r8, qword ptr [rdi + at_r8]
    mov r9, qword ptr [rdi + at_r9]
    mov r10, qword ptr [rdi + at_r10]
    mov r11, qword ptr [rdi + at_r11]
    mov r12, qword ptr [rdi + at_r12]
    mov r13, qword ptr [rdi + at_r13]
    mov r14, qword ptr [rdi + at_r14]
    mov r15, qword ptr [rdi + at_r15]
    mov rdi, qword ptr [rdi + at_rdi]
    iretq

# SYSCALL comes here, with the program's stack, its next address in rcx and its flags in r11.
.globl system_call
system_call:
    cmp byte ptr [in_program], 0
    je runtime
    mov qword ptr [program_stack], rsp
    mov rsp, qword ptr [frame]
    mov qword ptr [rsp + at_rdi], rdi
    mov rdi, rsp
    mov rsp, qword ptr [kernel_stack]
    mov qword ptr [rdi + at_rax], rax
    mov qword ptr [rdi + at_rip], rcx
    mov qword ptr [rdi + at_flags], r11
    mov rax, qword ptr [program_stack]
    mov qword ptr [rdi + at_rsp], rax
    mov qword ptr [rdi + at_cause], 256
    mov qword ptr [rdi + at_code], 0
    mov qword ptr [rdi + at_address], 0
    jmp leave

# Each exception pushes an error code or a zero, and its number. So does each interrupt.
trap:
    test byte ptr [rsp + 24], 3     # The code segment that it interrupted
    jz kernel_trap
    push rdi
    mov rdi, qword ptr [frame]
    mov qword ptr [rdi + at_rax], rax
    pop rax
    mov qword ptr [rdi + at_rdi], rax
    pop rax
    mov qword ptr [rdi + at_cause], rax
    pop rax
    mov qword ptr [rdi + at_code], rax
    pop rax
    mov qword ptr [rdi + at_rip], rax
    pop rax
    pop rax
    mov qword ptr [rdi + at_flags], rax
    pop rax
    mov qword ptr [rdi + at_rsp], rax
    mov rax, cr2
    mov qword ptr [rdi + at_address], rax

leave:
    mov qword ptr [rdi + at_rbx], rbx
    mov qword ptr [rdi + at_rcx], rcx
    mov qword ptr [rdi + at_rdx], rdx
    mov qword ptr [rdi + at_rsi], rsi
    mov qword ptr [rdi + at_rbp], rbp
    mov qword ptr [rdi + at_r8], r8
    mov qword ptr [rdi + at_r9], r9
    mov qword ptr [rdi + at_r10], r10
    mov qword ptr [rdi + at_r11], r11
    mov qword ptr [rdi + at_r12], r12
    mov qword ptr [rdi + at_r13], r13
    mov qword ptr [rdi + at_r14], r14
    mov qword ptr [rdi + at_r15], r15
    mov eax, 7
    xor edx, edx
    mov rcx, qword ptr [saved]
    xsave [rcx]
    mov eax, offset kernel_root
    mov cr3, rax
    mov byte ptr [in_program], 0
    mov eax, 7                      # The kernel's own modes for floats, and zeros, are those of a new program
    mov ecx, offset registers + PROGRAMS * 1024
    xrstor [rcx]
    xor eax, eax                    # The next program sees nothing in these
    mov ds, eax
    mov es, eax
    mov fs, eax
    mov gs, eax
    cld
    mov rsp, qword ptr [kernel_stack]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

# The gates of 32 exceptions and 16 interrupts, 16 bytes each.
.balign 16
.globl traps
traps:
.set number, 0
.rept 48
    .balign 16
    .if (number == 8) || (number >= 10 && number <= 14) || (number == 17) || (number == 21) || (number == 29) || (number == 30)
    .else
    push 0
    .endif
    push number
    jmp trap
    .set number, number + 1
.endr
.balign 16

# The ways out of this file.
other:
    jmp stop
runtime:
    jmp from_runtime
kernel_trap:
    jmp in_kernel

.section .gate_data, "aw", @nobits
.balign 4096
.globl kernel_root, registers, task, in_program
kernel_root: .skip 4096
registers: .skip (PROGRAMS * 2 + 1) * 1024 # XSAVE's area for each program, one that never changes, and one more for each program
task: .skip 104
kernel_stack: .skip 8
program_stack: .skip 8
frame: .skip 8
saved: .skip 8
in_program: .skip 1

.section .note.GNU-stack, "", @progbits
