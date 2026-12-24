/*//////////////////////////////////////////////////////////////////////////////
// File       : sarv.ld
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Linker memory map and section layout for bare-metal SARV applications.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
//////////////////////////////////////////////////////////////////////////////*/

/* Linker script for Rust programs on SARV. Sizes match sw/common/linker/linker.ld.
 * The simulation models in hw/models/SOC.v allow up to 512K ROM and 256K RAM. */
OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
    ROM (rx) : ORIGIN = 0x00000000, LENGTH = 32K
    RAM (rw) : ORIGIN = 0x80000000, LENGTH = 32K
}

_stack_size = DEFINED(_stack_size) ? _stack_size : 4K;

/* Interrupt handlers a program does not define fall back to the default one. */
PROVIDE(SupervisorSoft     = DefaultInterrupt);
PROVIDE(MachineSoft        = DefaultInterrupt);
PROVIDE(SupervisorTimer    = DefaultInterrupt);
PROVIDE(MachineTimer       = DefaultInterrupt);
PROVIDE(SupervisorExternal = DefaultInterrupt);
PROVIDE(MachineExternal    = DefaultInterrupt);
PROVIDE(ExceptionHandler   = DefaultException);

SECTIONS
{
    .text : {
        KEEP(*(.init.reset))
        *(.text .text.*)
        . = ALIGN(4);
    } > ROM

    .rodata : ALIGN(4) {
        *(.rodata .rodata.* .srodata .srodata.*)
        . = ALIGN(4);
    } > ROM

    .data : ALIGN(4) {
        _data_start = .;
        __global_pointer$ = . + 0x800;
        *(.sdata .sdata.* .data .data.*)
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

    _heap_start = ALIGN(_bss_end, 8);
    _stack_top  = ORIGIN(RAM) + LENGTH(RAM);
    _heap_end   = _stack_top - _stack_size;

    ASSERT(_heap_start <= _heap_end, "RAM overflow: .data + .bss + stack do not fit")

    /DISCARD/ : { *(.eh_frame .eh_frame_hdr) }
}
