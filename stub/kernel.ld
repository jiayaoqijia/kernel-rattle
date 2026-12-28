/* The kernel's image. The Rattle program is joined to it behind its last segment. */
ENTRY(start)
PHDRS {
    text PT_LOAD FLAGS(5);
    data PT_LOAD FLAGS(6);
    note PT_NOTE FLAGS(4);
}
SECTIONS {
    . = 0x40100000;
    .note.pvh : { KEEP(*(.note.pvh)) } :text :note
    . = 0x40100100;
    .gate : { *(.gate) } :text
    . = 0x40101000;
    .text : { *(.text .text.*) } :text
    .rattle.imports : { KEEP(*(.rattle.imports)) } :text
    .rodata : { *(.rodata .rodata.*) } :text
    . = 0x40200000;
    .data : { *(.data .data.*) *(.got .got.*) } :data
    . = 0x40201000;
    .directories (NOLOAD) : { *(.directories) } :data
    .gate_data (NOLOAD) : { *(.gate_data) } :data
    .bss (NOLOAD) : { *(.bss .bss.*) *(COMMON) } :data
    /DISCARD/ : { *(.eh_frame*) *(.comment) *(.gcc_except_table*) *(.note.gnu*) }
}
ASSERT(machine_run == 0x40100100 && kernel_root == 0x40205000, "../machine has these addresses")
ASSERT(directories == 0x40201000, "../kernel/specs/Paging.antt has this address")
