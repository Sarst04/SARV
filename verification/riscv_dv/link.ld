/* SARV riscv-dv linker script.
 * One ELF is used by both Spike and SARV:
 *   executable code: ROM at 0x00000000 (SARV reset PC)
 *   initialized data: RAM at 0x80000000
 *   stacks/BSS: RAM, zero-initialized by the SOC memory model
 *
 * Keep .tohost inside the output .data section: run_riscv_dv.py exports the
 * complete .data image and tb_verif.v loads it at RAM_BASE using +dmem.
 */
OUTPUT_ARCH(riscv)
ENTRY(_start)

MEMORY
{
  ROM (rx) : ORIGIN = 0x00000000, LENGTH = 70000
  RAM (rw) : ORIGIN = 0x80000000, LENGTH = 70000
}

SECTIONS
{
  .text : ALIGN(4)
  {
    KEEP(*(.text.init))
    *(.text .text.*)
    *(.rodata .rodata.*)
  } > ROM

  .data : ALIGN(16)
  {
    __data_start = .;
    *(.data .data.*)
    *(.tohost)
    /* the riscv-dv data pages: the memory state compared by the interrupt tests (Spike +signature symbols);
     * the stacks and the kernel (trap handler) data are outside, they legitimately differ when interrupts are taken */
    begin_signature = .;
    *(.region_0) *(.region_1) *(.region_2) *(.region_3)
    *(.region_4) *(.region_5) *(.region_6) *(.region_7)
    end_signature = .;
    *(.s_region_0) *(.s_region_1) *(.s_region_2) *(.s_region_3)
    *(.kernel_data)
    . = ALIGN(4);
    __data_end = .;
  } > RAM

  .bss (NOLOAD) : ALIGN(16)
  {
    *(.bss .bss.* COMMON)
  } > RAM

  .user_stack (NOLOAD) : { *(.user_stack) } > RAM
  .kernel_stack (NOLOAD) : { *(.kernel_stack) } > RAM

  _end = .;
  /DISCARD/ : { *(.comment) *(.riscv.attributes) }
}
