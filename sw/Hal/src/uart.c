#include "uart.h"

#define UART_BASE ((volatile int*)0x10000000)
#define UART_STAT ((volatile int*)0x10000004)

void uart_putc(int c) {
    // while ( ((*UART_STAT) & (0x2)) == 0b010 );
    *UART_BASE = c;
}

void uart_puts(const char *s) {
    while (*s) {
        uart_putc(*s++);
    }
}

void uart_putn(int n) {
    if (n < 0) {
        uart_putc('-');
        n = -n;
    }
    // Handle 0 correctly
    if (n == 0) {
        uart_putc('0');
        return;
    }
    // Recursive print for positive n
    if (n >= 10) {
        uart_putn(n / 10);
    }
    uart_putc('0' + (n % 10));
}

void uart_putu(unsigned int n) {
    if (n == 0) {
        uart_putc('0');
        return;
    }
    if (n >= 10) {
        uart_putu(n / 10);
    }
    uart_putc('0' + (n % 10));
}

void uart_putnl(int n) {
    uart_putn(n);
    uart_putc('\n');
}

void uart_putul(unsigned int n) {
    uart_putu(n);
    uart_putc('\n');
}


char uart_getc (void){
    while ( ((*UART_STAT) & (0x1)) == 0 );
    return *UART_BASE;
}

void uart_get_line(char *buffer, int max_len){
    int i = 0;
    char c;
    
    while (i < max_len - 1) {
        c = uart_getc();
        
        if (c == '\r' || c == '\n') {
            buffer[i] = '\0';
            return;
        }
        buffer[i++] = c;
    }
    
    buffer[max_len - 1] = '\0';
    return ;
}