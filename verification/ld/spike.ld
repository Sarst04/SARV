/* 
  Link script for Spike (reference): 
    code @0x80010000 (Spike has a boot ROM near 0x1000), 
    signature/data in RAM @0x80000000.
  Keep begin_signature/end_signature in sync with SIG_BASE/SIG_WORDS in tb/tb_verif.v. 
*/
OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS {
  . = 0x80010000;
  .init : { KEEP(*(.init.reset)) }
  .text : { *(.text .text.*) }
  . = 0x80000f00;
  .tohost (NOLOAD) : { *(.tohost) }
  . = 0x80001000;
  begin_signature = .;
  .sig (NOLOAD) : { . += 0x200; }
  end_signature = .;
}
