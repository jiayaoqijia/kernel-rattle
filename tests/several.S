# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# What several programs do to each other. The first argument names the way:
#   steady C    keeps the byte C in every register and in 1 MiB of memory for a while, and checks both
#   watch C     the same as steady, and says at the end that all was well
#   dirty       fills 640 MiB with ones, and ends
#   spy         reads until the program before it has ended, and then looks for a byte that isn't zero in 640 MiB of new memory
#   hungry      writes to 660 MiB, page by page, and waits
#   again       the same as spy, but it maps and unmaps its memory many times
#   chatty C    writes the byte C 20000 times, one call for each
#   leave       puts its data segment into the segment registers again and again
#   find        looks for another program's value there
# Status 99 means that the program saw what it must not see.

.intel_syntax noprefix
.section .text
.globl _start
_start:
    mov rsi, qword ptr [rsp + 16]
    mov al, byte ptr [rsi]
    cmp al, 's'
    je s
    cmp al, 'd'
    je dirty
    cmp al, 'w'
    je steady
    cmp al, 'h'
    je hungry
    cmp al, 'a'
    je again
    cmp al, 'c'
    je chatty
    cmp al, 'l'
    je leave_segments
    cmp al, 'f'
    je find_segments
    mov edi, 98
    jmp leave
s:  cmp byte ptr [rsi + 1], 't'
    je steady
    jmp spy
broken:
    mov edi, 99
    jmp leave
good:
    xor edi, edi
leave:
    mov eax, 231
    syscall

# new(rsi) -> rax: so many bytes of new memory
new:
    mov eax, 9
    xor edi, edi
    mov edx, 3
    mov r10d, 0x22
    syscall
    test rax, rax
    js broken
    ret

steady:
    mov rsi, qword ptr [rsp + 24]
    movzx ebp, byte ptr [rsi]
    mov rax, 0x0101010101010101
    imul rbp, rax
    mov esi, 1 << 20
    call new
    mov rbx, rax
    mov rdi, rax
    mov rax, rbp
    mov ecx, 1 << 17
    rep stosq
    vmovq xmm0, rbp
    vpbroadcastq ymm0, xmm0
    .irp r, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    vmovdqa ymm\r, ymm0
    .endr
    .irp r, r8, r9, r10, r12, r13, r14, r15
    mov \r, rbp
    .endr
    mov rsi, 300                        # So many rounds, far more than one turn
1:  mov ecx, 1 << 20
2:  .irp r, r8, r9, r10, r12, r13, r14, r15
    cmp \r, rbp
    jne broken
    .endr
    sub ecx, 8
    cmp qword ptr [rbx + rcx], rbp
    jne broken
    jnz 2b
    test ecx, ecx
    jnz 2b
    .irp r, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
    vpcmpeqq ymm0, ymm\r, ymm1
    vpmovmskb eax, ymm0
    cmp eax, -1
    jne broken
    .endr
    vmovq rax, xmm1
    cmp rax, rbp
    jne broken
    dec rsi
    jnz 1b
    mov rsi, qword ptr [rsp + 16]
    cmp byte ptr [rsi], 'w'
    jne good
    mov eax, 1
    mov edi, 2
    lea rsi, [rip + well]
    mov edx, 9
    syscall
    jmp good
well: .ascii "all well\n"

dirty:
    mov esi, 640 << 20
    call new
    mov rdi, rax
    mov rax, -1
    mov ecx, 80 << 20
    rep stosq
    jmp good

# end(): reads the standard input until it ends
end:
    push rax
1:  xor eax, eax
    xor edi, edi
    mov rsi, rsp
    mov edx, 1
    syscall
    cmp rax, 1
    je 1b
    pop rax
    ret

spy:
    call end
    mov esi, 640 << 20
    call new
    mov rdi, rax
    xor eax, eax
    mov ecx, 80 << 20
    repe scasq
    jne broken
    jmp good

again:
    call end
    mov ebp, 200
1:  mov esi, 1 << 20
    call new
    mov rbx, rax
    mov rdi, rax
    xor eax, eax
    mov ecx, 1 << 20
    repe scasb
    jne broken
    mov rdi, rbx
    mov eax, -1
    mov ecx, 1 << 20
    rep stosb
    mov eax, 11
    mov rdi, rbx
    mov esi, 1 << 20
    syscall
    test rax, rax
    jnz broken
    dec ebp
    jnz 1b
    jmp good

hungry:
    mov esi, 660 << 20
    call new
    mov ecx, 660 << 8
1:  mov byte ptr [rax], 1
    add rax, 4096
    dec ecx
    jnz 1b
    mov rcx, 400000000
1:  dec rcx
    jnz 1b
    jmp good

leave_segments:
    mov ecx, 30000000
    mov eax, ss
1:  mov gs, eax
    mov fs, eax
    mov ds, eax
    dec ecx
    jnz 1b
    jmp good

find_segments:
    mov ecx, 30000000
1:  mov eax, gs
    mov edx, fs
    or eax, edx
    mov edx, ds
    or eax, edx
    jnz broken
    dec ecx
    jnz 1b
    jmp good

chatty:
    mov rbx, qword ptr [rsp + 24]
    mov ebp, 20000
1:  mov eax, 1
    mov edi, 1
    mov rsi, rbx
    mov edx, 1
    syscall
    cmp rax, 1
    jne broken
    dec ebp
    jnz 1b
    jmp good

.section .note.GNU-stack, "", @progbits
