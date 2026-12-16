/* =============================================================================
 * Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
 * Created       : 2026-12-16
 * Description   : SARV linker layout.
 * Project       : MicroPython on SARV
 * =============================================================================
 * Memory sizes come from the Makefile: --defsym=__rom_length / __ram_length / __stack_length.
 * ROM and RAM must not be larger than the models in hw/models/SOC.v. 
 */

OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
    ROM (rx) : ORIGIN = 0x00000000, LENGTH = __rom_length
    RAM (rw) : ORIGIN = 0x80000000, LENGTH = __ram_length
}

SECTIONS
{
    .text : {
        KEEP(*(.init.reset))
        *(.text .text.*)
        *(.rodata .rodata.* .srodata .srodata.*)
        . = ALIGN(4);
    } > ROM

    .data : ALIGN(4) {
        _data_start = .;
        *(.data .data.*)
        __global_pointer$ = . + 0x800;
        *(.sdata .sdata.*)
        . = ALIGN(4);
        _data_end = .;
    } > RAM AT > ROM
    _data_load = LOADADDR(.data);

    .bss (NOLOAD) : ALIGN(4) {
        _bss_start = .;
        *(.sbss .sbss.* .bss .bss.* COMMON)
        . = ALIGN(4);
        _bss_end = .;
    } > RAM

    .stack (NOLOAD) : ALIGN(16) {
        _stack_bottom = .;
        . += __stack_length;
        _stack_top = .;
    } > RAM

    /* the GC heap gets all RAM that is left */
    _heap_start = _stack_top;
    _heap_end   = ORIGIN(RAM) + LENGTH(RAM);

    /DISCARD/ : { *(.eh_frame .eh_frame_hdr .comment .note.*) }
}
