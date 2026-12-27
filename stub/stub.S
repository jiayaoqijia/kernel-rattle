# Copyright 2026 The kernel-rattle Authors
# SPDX-License-Identifier: GPL-3.0-only

# The only code in this kernel that isn't Rattle, and so the only code of it that no proof covers.
#
# It starts the processor, enters and leaves user mode, and reaches the devices. It decides nothing:
# each function here keeps a contract of ../kernel/src/machine.rt, which the kernel's verdict assumes.
#
# One processor, and interrupts stay off. Every address below 4 GiB is mapped to itself.

.intel_syntax noprefix

# ../kernel/src/machine.rt has the same numbers.
.set TABLES, 0x4000000              # Where the page tables of the program lie
.set TABLE_WORDS, 515 * 512
.set USER, 0x4400000                # Where its memory begins
.set USER_MOST, 0x40000000          # 1 GiB is what the tables can map

# Offsets into `Frame`.
.set at_rax, 0; .set at_rbx, 8; .set at_rcx, 16; .set at_rdx, 24; .set at_rsi, 32; .set at_rdi, 40; .set at_rbp, 48; .set at_rsp, 56
.set at_r8, 64; .set at_r9, 72; .set at_r10, 80; .set at_r11, 88; .set at_r12, 96; .set at_r13, 104; .set at_r14, 112; .set at_r15, 120
.set at_rip, 128; .set at_flags, 136; .set at_cause, 144; .set at_code, 152; .set at_address, 160

# The kernel's own stack grows down from 64 MiB, and its image ends below 16 MiB.
.set stack_top, 0x4000000
.set stack_size, 16 << 20

.set KERNEL_CODE, 0x08
.set KERNEL_DATA, 0x10
.set USER_DATA, 0x18 + 3
.set USER_CODE, 0x20 + 3
.set TASK, 0x28

# QEMU's `-kernel` looks for this note, and starts at `start` in 32-bit mode without paging.
.section .note.pvh, "a", @note
    .long 4, 8, 18
    .asciz "Xen"
    .quad start

.section .text, "ax", @progbits

.code32
.globl start
start:
    cli
    cld
    mov esp, stack_top
    mov dword ptr [start_info], ebx

    # 2 MiB pages from 0 to 4 GiB, for the kernel only. 0xe3 is present, writable, accessed, dirty, large.
    mov edi, offset directories
    mov eax, 0xe3
    xor ecx, ecx
1:  mov dword ptr [edi + ecx * 8], eax
    mov dword ptr [edi + ecx * 8 + 4], 0
    add eax, 0x200000
    inc ecx
    cmp ecx, 2048
    jne 1b
    mov eax, offset directories + 0x63
    xor ecx, ecx
2:  mov dword ptr [kernel_pointers + ecx * 8], eax
    add eax, 0x1000
    inc ecx
    cmp ecx, 4
    jne 2b
    mov dword ptr [kernel_root], offset kernel_pointers + 0x63

    mov eax, offset kernel_root
    mov cr3, eax
    mov eax, 0x40620                # PAE, OSFXSR, OSXMMEXCPT, OSXSAVE
    mov cr4, eax
    mov ecx, 0xc0000080             # EFER: SYSCALL, long mode, no-execute
    mov eax, 0x901
    xor edx, edx
    wrmsr
    mov eax, 0x80010033             # Paging, write protection, FPU errors, FPU, protection
    mov cr0, eax
    lgdt [segments_pointer]
    ljmp KERNEL_CODE, offset start64

.code64
start64:
    mov eax, KERNEL_DATA
    mov ds, eax
    mov es, eax
    mov ss, eax
    xor eax, eax
    mov fs, eax
    mov gs, eax
    mov rsp, stack_top

    xor ecx, ecx                    # x87, SSE and AVX registers
    mov eax, 7
    xor edx, edx
    xsetbv

    # The task segment, whose address is spread over its descriptor.
    mov eax, offset task
    mov word ptr [segments + TASK + 2], ax
    shr eax, 16
    mov byte ptr [segments + TASK + 4], al
    mov byte ptr [segments + TASK + 7], ah
    mov word ptr [task + 102], 104  # Its table of ports begins past its end, so the program may use none
    mov eax, TASK
    ltr ax

    # 32 exceptions, each through an interrupt gate for the kernel only.
    mov esi, offset traps
    mov edi, offset gates
    mov ecx, 32
3:  mov word ptr [rdi], si
    mov word ptr [rdi + 2], KERNEL_CODE
    mov word ptr [rdi + 4], 0x8e00
    mov eax, esi
    shr eax, 16
    mov word ptr [rdi + 6], ax
    mov qword ptr [rdi + 8], 0
    add esi, 16
    add edi, 16
    dec ecx
    jnz 3b
    lidt [gates_pointer]

    mov ecx, 0xc0000081             # STAR
    xor eax, eax
    mov edx, KERNEL_CODE
    wrmsr
    mov ecx, 0xc0000082             # LSTAR
    mov eax, offset system_call
    xor edx, edx
    wrmsr
    mov ecx, 0xc0000084             # SFMASK: every flag
    mov eax, 0xfffffffd
    xor edx, edx
    wrmsr

    # `main` with one argument, its name. The runtime takes the page of `argv` as the stack's first.
    sub rsp, 4096
    mov rax, 0x006c656e72656b       # "kernel"
    push rax
    mov rcx, rsp
    push 0                          # The end of the auxiliary vector, of the environment, of `argv`
    push 0
    push 0
    push 0
    push rcx
    push 1
    mov edi, 1
    lea rsi, [rsp + 8]
    lea rdx, [rsp + 24]
    call main
    jmp stop

# --- The functions of machine.rt ---

# memory() -> Memory, whose address is in rdi: five slices.
.globl machine_memory
machine_memory:
    cmp byte ptr [given], 0
    jne stop
    mov byte ptr [given], 1
    mov eax, dword ptr [start_info]
    cmp dword ptr [rax], 0x336ec578
    jne stop
    cmp dword ptr [rax + 12], 1     # One module, which QEMU puts at the end of memory
    jne stop
    mov rsi, qword ptr [rax + 16]
    mov rcx, qword ptr [rsi]        # Its address, and its size
    mov rdx, qword ptr [rsi + 8]
    mov qword ptr [rdi + 48], rcx
    mov qword ptr [rdi + 56], rdx
    and rcx, -4096
    sub rcx, USER
    jbe stop
    mov rdx, rcx                    # Half of what is left is the program's, up to 1 GiB
    shr rdx, 1
    and rdx, -4096
    cmp rdx, USER_MOST
    jbe 1f
    mov edx, USER_MOST
1:  mov qword ptr [user_length], rdx
    mov qword ptr [rdi], TABLES
    mov qword ptr [rdi + 8], TABLE_WORDS
    mov qword ptr [rdi + 16], USER
    mov qword ptr [rdi + 24], rdx
    sub rcx, rdx                    # and the rest is for files
    add rdx, USER
    mov qword ptr [rdi + 32], rdx
    mov qword ptr [rdi + 40], rcx
    mov rsi, qword ptr [rax + 24]   # The command line, up to its zero
    mov qword ptr [rdi + 64], rsi
    xor ecx, ecx
2:  cmp byte ptr [rsi + rcx], 0
    je 3f
    inc rcx
    jmp 2b
3:  mov qword ptr [rdi + 72], rcx
    mov rax, rdi
    ret

# console(text, length, other): each byte to the first serial port or the second, once it has room.
.globl machine_console
machine_console:
    mov r8, rsi
    mov rsi, rdi
    mov r9d, 0x3f8                  # The first port's registers. The second's are 0x100 lower
    test dl, dl
    jz 1f
    mov r9d, 0x2f8
1:  test r8, r8
    jz 3f
    lea edx, [r9 + 5]
2:  in al, dx
    test al, 0x20
    jz 2b
    mov edx, r9d
    lodsb
    out dx, al
    dec r8
    jmp 1b
3:  ret

# output(bytes, length): each byte to QEMU's debug port, which writes them to a file.
.globl machine_output
machine_output:
    mov rcx, rsi
    mov rsi, rdi
    mov edx, 0xe9
    rep outsb
    ret

# clock() -> nanoseconds: the counter of the timer at 0xfed00000, whose first register has its period, in 10^-15 s.
.globl machine_clock
machine_clock:
    mov ecx, 0xfed00000
    or dword ptr [rcx + 0x10], 1    # It counts from the first call on
    mov rax, qword ptr [rcx + 0xf0]
    mov ecx, dword ptr [rcx + 4]
    mul rcx
    mov ecx, 1000000
    div rcx
    ret

# off(status): gives the status to the host as the last byte of the output, and ends QEMU.
.globl machine_off
machine_off:
    mov eax, edi
    mov edx, 0xe9
    out dx, al
    mov edx, 0xf4
    out dx, eax
stop:
    cli
    hlt
    jmp stop

# run(frame, tables, their length, user, its length): runs the program until it enters the kernel.
.globl machine_run
machine_run:
    cmp rsi, TABLES                 # The contract is about this memory, so stop at any other
    jne stop
    cmp rdx, TABLE_WORDS
    jne stop
    cmp rcx, USER
    jne stop
    cmp r8, qword ptr [user_length]
    jne stop

    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    mov qword ptr [kernel_stack], rsp
    mov qword ptr [task + 4], rsp   # Where an exception in the program pushes
    mov qword ptr [frame], rdi
    mov byte ptr [in_program], 1
    mov eax, 7
    xor edx, edx
    xrstor [registers]
    mov cr3, rsi

    push USER_DATA
    push qword ptr [rdi + at_rsp]
    mov rax, qword ptr [rdi + at_flags]
    and eax, 0xcd5                  # Only what arithmetic sets, and the direction
    or eax, 2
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

# --- The ways back ---

# SYSCALL comes here, with the program's stack, its next address in rcx and its flags in r11.
system_call:
    cmp byte ptr [in_program], 0
    je from_runtime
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

# Each exception pushes an error code or a zero, and its number.
.balign 16
traps:
.set number, 0
.rept 32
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

trap:
    test byte ptr [rsp + 24], 3     # The code segment that it interrupted
    jz fault
    push rdi
    mov rdi, qword ptr [frame]
    mov qword ptr [rdi + at_rax], rax
    pop qword ptr [rdi + at_rdi]
    pop qword ptr [rdi + at_cause]
    pop qword ptr [rdi + at_code]
    pop qword ptr [rdi + at_rip]
    pop rax
    pop qword ptr [rdi + at_flags]
    pop qword ptr [rdi + at_rsp]
    pop rax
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
    xsave [registers]
    mov eax, offset kernel_root
    mov cr3, rax
    mov byte ptr [in_program], 0
    fninit                          # The kernel's own modes for floats
    ldmxcsr dword ptr [default_modes]
    vzeroupper
    cld
    mov rsp, qword ptr [kernel_stack]
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret

# An exception in the kernel itself. Says so, and stops with status 125.
fault:
    mov edi, offset fault_text
    mov esi, offset fault_length
    mov edx, 1
    call machine_console
    mov edi, 125
    jmp machine_off

# --- What Rattle's runtime expects of libc and Linux ---

# It makes a few system calls of its own as it starts, from kernel mode.
from_runtime:
    cmp eax, 97                     # getrlimit: the stack below
    jne 1f
    mov qword ptr [rsi], stack_size
    mov qword ptr [rsi + 8], stack_size
    xor eax, eax
    jmp rcx
1:  cmp eax, 9                      # mmap: whole pages of an arena, which nothing frees
    jne 2f
    mov rax, qword ptr [arena_next]
    lea rsi, [rsi + rax + 4095]
    and rsi, -4096
    cmp rsi, offset arena_end
    ja 2f
    mov qword ptr [arena_next], rsi
    jmp rcx
2:  cmp eax, 14                     # rt_sigprocmask, which it asks whether the stack goes down to rsi
    jne 3f
    mov rax, -22                    # It does
    cmp rsi, stack_top - stack_size
    jae 4f
    mov rax, -14                    # It doesn't
4:  jmp rcx
3:  mov rax, -38                    # No such call
    jmp rcx

# One thread, so its values lie in one array.
.globl pthread_key_create
.hidden pthread_key_create
pthread_key_create:
    mov eax, dword ptr [keys]
    mov dword ptr [rdi], eax
    inc dword ptr [keys]
    xor eax, eax
    ret
.globl pthread_getspecific
.hidden pthread_getspecific
pthread_getspecific:
    mov edi, edi
    mov rax, qword ptr [values + rdi * 8]
    ret
.globl pthread_setspecific
.hidden pthread_setspecific
pthread_setspecific:
    mov edi, edi
    mov qword ptr [values + rdi * 8], rsi
    xor eax, eax
    ret
.globl pthread_self
.hidden pthread_self
pthread_self:
    mov eax, 1
    ret
.globl pthread_create, pthread_detach
.hidden pthread_create, pthread_detach
pthread_create:
pthread_detach:
    mov eax, 11
    ret
.globl mprotect
.hidden mprotect
mprotect:
    xor eax, eax
    ret
.globl exit
.hidden exit
exit:
    jmp machine_off

.section .rodata, "a", @progbits
fault_text:
    .ascii "kernel: an exception in the kernel itself\n"
.set fault_length, . - fault_text
.balign 8
default_modes:
    .long 0x1f80

.section .data, "aw", @progbits
.balign 16
segments:
    .quad 0
    .quad 0x00af9a000000ffff        # Kernel's code and data
    .quad 0x00cf92000000ffff
    .quad 0x00cff2000000ffff        # The program's data and code
    .quad 0x00affa000000ffff
    .quad 0x0000890000000067        # The task, whose address `start64` fills in
    .quad 0
arena_next:
    .quad arena
segments_pointer:
    .word . - segments - 1
    .quad segments
gates_pointer:
    .word 32 * 16 - 1
    .quad gates
.balign 64
registers:                          # XSAVE's area. The program starts with the default modes and zeros
    .word 0x37f
    .skip 22
    .long 0x1f80
    .skip 36
    .skip 1024 - 64

.section .bss, "aw", @nobits
.balign 4096
kernel_root: .skip 4096
directories: .skip 4 * 4096
arena: .skip 16 * 4096
arena_end:
gates: .skip 32 * 16
task: .skip 104
kernel_stack: .skip 8
program_stack: .skip 8
frame: .skip 8
user_length: .skip 8
values: .skip 64 * 8
keys: .skip 4
start_info: .skip 4
in_program: .skip 1
given: .skip 1

# The program's tables name this page by its address, so the linker puts it at a fixed one.
.section .kernel_pointers, "aw", @nobits
.globl kernel_pointers
kernel_pointers: .skip 4096

.section .note.GNU-stack, "", @progbits
