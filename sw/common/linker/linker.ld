/*//////////////////////////////////////////////////////////////////////////////
// File       : linker.ld
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-2
// Description: Linker script for the SARV
//
// Revisions:
//   2026-12-2 - Initial release
//////////////////////////////////////////////////////////////////////////////*/

OUTPUT_ARCH("riscv")

MEMORY
{
    ROM (rx)    : ORIGIN = 0x00000000, LENGTH = 32K
    RAM (rw)    : ORIGIN = 0x80000000, LENGTH = 32K
}

ENTRY(reset_handler)

__stack_size = DEFINED(__stack_size) ? __stack_size : 2K;
__heap_size  = DEFINED(__heap_size)  ? __heap_size  : 2K;

PROVIDE( __rom_start    = ORIGIN(ROM));
PROVIDE( __rom_end      = ORIGIN(ROM) + LENGTH(ROM));

PROVIDE( __ram_start    = ORIGIN(RAM));
PROVIDE( __ram_end      = ORIGIN(RAM) + LENGTH(RAM));

SECTIONS
{

    /* ROM */
    
    .init 0x00000000 : {
        KEEP (*(.init.reset))
        KEEP (*(.init.*)) 
    } > ROM
    
    .text : {
        . = ALIGN(4);
        __text_start = .;
        *(.text .text.*)
        . = ALIGN(4);
        __text_end = .;
    } > ROM
    
    .rodata : {
        . = ALIGN(4);
        __rodata_start = .;
        *(.rodata .rodata.*)
        . = ALIGN(4);
        __rodata_end = .;

    } > ROM

    .srodata : {
        . = ALIGN(4);
        __srodata_start = .;
        *(.srodata .srodata.*)
        . = ALIGN(4);
        __srodata_end = .;
    } > ROM

    
    /* RAM */

    .data : AT(ADDR(.srodata) + SIZEOF(.srodata)) {
        . = ALIGN(4);
        __data_start = .;
        *(.data .data.*)
        . = ALIGN(4);
        __data_end = .;
    } > RAM
    __data_load_start = LOADADDR(.data);
    __data_size = SIZEOF(.data);
    
    .sdata : AT(__data_load_start + __data_size) {
        . = ALIGN(4);
        __sdata_start = .;
        *(.sdata .sdata.*)
        . = ALIGN(4);
        __sdata_end = .;
    } > RAM
    __sdata_load_start = LOADADDR(.sdata);
    __sdata_size = SIZEOF(.sdata);
    PROVIDE(__global_pointer = __sdata_start + 0x800);
    
    .bss (NOLOAD) : {
        . = ALIGN(4);
        __bss_start = .;
        *(.bss .bss.*)
        *(COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > RAM
    
    .sbss (NOLOAD) : {
        . = ALIGN(4);
        __sbss_start = .;
        *(.sbss .sbss.*)
        . = ALIGN(4);
        __sbss_end = .;
    } > RAM
    
    /* HEAP */
    .heap (NOLOAD) : {
        . = ALIGN(4);
        __heap_start = .;
        PROVIDE(_heap_start = __heap_start);
        . += __heap_size;
        __heap_end = .;
        PROVIDE(_heap_end = __heap_end);
    } > RAM


    /* STACK */
    .stack (NOLOAD) : {
        . = ALIGN(16);
        __stack_bottom = .;
        . += __stack_size;
        . = ALIGN(16);
        __stack_top = .;
        PROVIDE(__stack_pointer = .);
    } > RAM
        
    /* Discard */
    /DISCARD/ : {
        *(.comment)
        *(.note.*)
        *(.eh_frame)
        *(.eh_frame_hdr)
        *(.ARM.exidx*)
        *(.gnu.linkonce.armexidx.*)
    }
}