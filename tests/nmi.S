# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# System calls in a loop, with a stack pointer that nothing may use. nmi.py interrupts it all the while.
.intel_syntax noprefix
.globl _start
_start:
    mov eax, 1                          # Says that it is there
    mov edi, eax
    mov edx, eax
    lea rsi, [rip + here]
    syscall
    mov ebx, 300000
    xor esp, esp
1:  mov eax, 100000
    mov r12, rbx
    not r12
    syscall
    cmp rax, -38
    jne 2f
    not r12
    cmp r12, rbx
    jne 2f
    dec ebx
    jnz 1b
2:  mov edi, ebx
    test ebx, ebx
    setne dil
    mov eax, 231
    syscall
here: .ascii "!"
.section .note.GNU-stack, "", @progbits
