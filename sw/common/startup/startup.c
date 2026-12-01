////////////////////////////////////////////////////////////////////////////////
// File       : startup.c
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-2
// Description: 
//
// Revisions:
//   2026-12-2 - Initial release
////////////////////////////////////////////////////////////////////////////////

extern char __stack_pointer[];
extern char __global_pointer[];

extern char __data_load_start[], __data_start[], __data_end[];
extern char __sdata_load_start[], __sdata_start[], __sdata_end[];
extern char __bss_start[], __bss_end[];
extern char __sbss_start[], __sbss_end[];

void __attribute__((noreturn)) _hang(void);
extern void _trap_handler(void);
void        _init_data(void);
extern int  main(void);

void __attribute__((used, section(".init.reset"))) reset_handler(void) {
    
    __asm__ volatile(
        ".option push\n"
        ".option norelax\n"
        "la sp, __stack_pointer\n"
        ".option pop\n"
    );
    
    __asm__ volatile(
        ".option push\n"
        ".option norelax\n"
        
        "la gp, __global_pointer\n"
        
        ".option pop\n"
    );
    
    __asm__ volatile(
        "la t0, _trap_handler\n"
        "csrw mtvec, t0\n"
    );
    

    _init_data();

    __asm__ volatile(
        "li t0, 0x8\n"           /* MIE bit mask */
        "csrs mstatus, t0\n"     /* Set MIE bit in mstatus */
    );

    __asm__ volatile(
        "li x28, 0x800\n"
        "csrs mie, x28\n"     /*set MEI in MIE */
        "csrwi 0x7C0, 0 \n"
        "csrwi 0x7C4, 1 \n"
    );

    main();

    _hang();
}

void __attribute__((used, section(".init"))) _init_data(void) {
    
    char *src, *dst;

    // .data
    src = __data_load_start;
    dst = __data_start;
    while (dst < __data_end)
        *dst++ = *src++;

    // .sdata
    src = __sdata_load_start;
    dst = __sdata_start;
    while (dst < __sdata_end)
        *dst++ = *src++;

    // .bss
    dst = __bss_start;
    while (dst < __bss_end)
        *dst++ = 0;

    // .sbss
    dst = __sbss_start;
    while (dst < __sbss_end)
        *dst++ = 0;
}

#define END     ((volatile int*)0x20000000)

void __attribute__((weak, noreturn)) _hang(void) {
    while (1) {
        * END = 1; 
    }
}