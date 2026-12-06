/* 
  Link script for the SARV RTL testbench: 
    code in ROM @0, 
    signature/data in RAM @0x80000000.
   Keep begin_signature/end_signature in sync with SIG_BASE/SIG_WORDS in tb/tb_verif.v. 
*/
OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS {
  . = 0x0;
  .init : { KEEP(*(.init.reset)) }
  .text : { *(.text .text.*) }
  . = 0x80000f00;
  .tohost (NOLOAD) : { *(.tohost) }
  . = 0x80001000;
  begin_signature = .;
  .sig (NOLOAD) : { . += 0x200; }
  end_signature = .;
}
