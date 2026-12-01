////////////////////////////////////////////////////////////////////////////////
// File       : trap_handler.c
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-2
// Description: 
//
// Revisions:
//   2026-12-2 - Initial release
////////////////////////////////////////////////////////////////////////////////

#define END     ((volatile int*)0x20000000)

void __attribute__((weak, interrupt)) _trap_handler(void) {
    * END = 1; 
}