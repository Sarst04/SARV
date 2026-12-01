#ifndef UART_H
#define UART_H

void uart_putc(int c);
void uart_puts(const char *s);
void uart_putn(int n);        // signed decimal
void uart_putu(unsigned int n); // unsigned decimal
void uart_putnl(int n);       // signed decimal + newline
void uart_putul(unsigned int n); // unsigned decimal + newline


char uart_getc();

void uart_get_line(char *, int);
#endif