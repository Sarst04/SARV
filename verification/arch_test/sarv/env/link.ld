/* riscv-arch-test link script for the SARV RTL testbench.
 *   code (.text.init/.text) in ROM @0x0, the initial image of .data right after it (ROM),
 *   .data/.bss run from RAM @0x80000000.  RVMODEL_BOOT (model_test.h) copies .data ROM -> RAM.
 * RAM size follows hw/models/SOC.v (70000 bytes).  ROM is 2 MiB: several arch tests (e.g. jal-01, beq-01)
 * are far larger than SARV's default 70000-byte ROM, so 'make arch-test' builds a simulator whose
 * instruction memory is enlarged to 2 MiB */
OUTPUT_ARCH( "riscv" )
ENTRY(rvtest_entry_point)

MEMORY
{
  ROM (rx) : ORIGIN = 0x00000000, LENGTH = 2M
  RAM (rw) : ORIGIN = 0x80000000, LENGTH = 70000
}

SECTIONS
{
  .text.init : { *(.text.init) } > ROM
  .text      : { *(.text) *(.text.*) } > ROM

  .data : ALIGN(16)
  {
    __data_start = .;
    *(.data) *(.data.string) *(.data.*)
    . = ALIGN(4);
    __data_end = .;
  } > RAM AT > ROM
  __data_lma = LOADADDR(.data);

  .bss : { *(.bss) *(.bss.*) } > RAM
  _end = .;
}
