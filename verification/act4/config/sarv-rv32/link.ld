/* ACT4 linker script for SARV.
 *
 * SARV is a Harvard-style SoC (hw/models/SOC.v):
 *   - instruction fetch comes only from the ROM at 0x0000_0000 (it is also readable by loads),
 *   - the only writable memory is the RAM at 0x8000_0000.
 * Code and read-only data therefore go to ROM; .data, .bss and the stack go to RAM.
 *
 * ROM_LENGTH/RAM_LENGTH must match sail.json (memory.regions) and the simulator built by
 * verification/Makefile (the ACT4 simulator enlarges the ROM, see ACT_ROM_BYTES there).
 * Code is compiled with -mcmodel=medany; auipc+addi wraps modulo 2^32 on RV32, so it reaches
 * the RAM from the ROM.
 */
ROM_ORIGIN = 0x00000000;
ROM_LENGTH = 0x00800000;   /* 8 MiB, see ACT_ROM_BYTES */
RAM_ORIGIN = 0x80000000;
RAM_LENGTH = 0x00040000;   /* 256 KiB, DATA_MEMORY_END_ADDR - DATA_MEMORY_BASE_ADDR in SOC.v */
TEST_BASE  = ROM_ORIGIN;   /* reset vector */
NUM_HARTS  = 1;

/* Most users should not need to modify anything below this line. */
STACK_SIZE = 0x4000;

OUTPUT_ARCH( "riscv" )
ENTRY(rvtest_entry_point)

MEMORY
{
  rom (rx)  : ORIGIN = ROM_ORIGIN, LENGTH = ROM_LENGTH
  ram (rw)  : ORIGIN = RAM_ORIGIN, LENGTH = RAM_LENGTH
}

PROVIDE(__stack_size = STACK_SIZE);
PROVIDE(__num_harts = NUM_HARTS);

SECTIONS
{
  ASSERT(TEST_BASE >= ORIGIN(rom) && TEST_BASE < ORIGIN(rom) + LENGTH(rom), "TEST_BASE is outside ROM")

  .text.init   TEST_BASE : { *(.text.init) } > rom
  .text.rvtest . : { *(.text.rvtest) *(.text.rvtest.*) } > rom

  . = ALIGN(0x4000);
  .rodata . : { *(.rodata) *(.rodata.*) *(.srodata) *(.srodata.*) } > rom

  /* Out-of-line DUT helpers and everything else that is code. */
  . = ALIGN(0x1000);
  .text.rvmodel . : { *(.text.rvmodel) *(.text.rvmodel.*) *(.text) *(.text.*) } > rom

  .data   RAM_ORIGIN : { *(.data) *(.data.*) *(.sdata) *(.sdata.*) } > ram

  . = ALIGN(16);
  .bss . : {
    __bss_start = .;
    *(.sbss) *(.sbss.*) *(.bss) *(.bss.*) *(COMMON)
    . = ALIGN(16);
    __bss_end = .;
  } > ram

  . = ALIGN(16);
  __stack_bottom = .;
  . += __stack_size * __num_harts;
  __stack_top = .;

  . = ALIGN(0x1000);
  _end = .;

  ASSERT(_end <= ORIGIN(ram) + LENGTH(ram), "ACT data/bss/stack exceed the SARV RAM; see RAM_LENGTH in link.ld and sail.json")
  ASSERT(SIZEOF(.text.rvmodel) + SIZEOF(.rodata) + SIZEOF(.text.rvtest) + SIZEOF(.text.init) <= LENGTH(rom), "ACT ELF exceeds the ROM")
}
