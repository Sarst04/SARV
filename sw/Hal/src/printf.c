// printf.c
#include "printf.h"
#include "uart.h"

static void printf_putc(char c) {
    uart_putc(c);
}

static void printf_puts(const char *s) {
    while (*s) {
        uart_putc(*s++);
    }
}

static void printf_putn(int n) {
    if (n < 0) {
        printf_putc('-');
        n = -n;
    }
    
    if (n >= 10) {
        printf_putn(n / 10);
    }
    printf_putc('0' + (n % 10));
}

static void printf_putu(unsigned int n) {
    if (n >= 10) {
        printf_putu(n / 10);
    }
    printf_putc('0' + (n % 10));
}

// Helper function to calculate the number of digits in hexadecimal
static int hex_digits(unsigned int n) {
    int digits = 1;
    while (n >= 16) {
        digits++;
        n /= 16;
    }
    return digits;
}

static void printf_putx_lower(unsigned int n, int width, int zero_pad) {
    const char *hex = "0123456789abcdef";
    int digits = hex_digits(n);
    
    // Apply zero-padding if specified and needed
    if (zero_pad && width > digits) {
        for (int i = 0; i < width - digits; i++) {
            printf_putc('0');
        }
    }
    
    if (n >= 16) {
        printf_putx_lower(n / 16, 0, 0); // No padding for recursive calls
    }
    printf_putc(hex[n & 0xF]);
}

static void printf_putx_upper(unsigned int n, int width, int zero_pad) {
    const char *hex = "0123456789ABCDEF";
    int digits = hex_digits(n);
    
    // Apply zero-padding if specified and needed
    if (zero_pad && width > digits) {
        for (int i = 0; i < width - digits; i++) {
            printf_putc('0');
        }
    }
    
    if (n >= 16) {
        printf_putx_upper(n / 16, 0, 0); // No padding for recursive calls
    }
    printf_putc(hex[n & 0xF]);
}

static void printf_format(const char *fmt, va_list args) {
    char c;
    int i;
    unsigned int u;
    char *s;
    void *p;
    
    while (*fmt) {
        if (*fmt != '%') {
            printf_putc(*fmt++);
            continue;
        }
        
        fmt++; // Skip '%'
        
        // Parse format flags and width
        int width = 0;
        int zero_pad = 0;
        
        // Check for zero-padding flag
        if (*fmt == '0') {
            zero_pad = 1;
            fmt++;
        }
        
        // Parse width specifier
        while (*fmt >= '0' && *fmt <= '9') {
            width = width * 10 + (*fmt - '0');
            fmt++;
        }
        
        switch (*fmt) {
            case 'c':
                c = (char)va_arg(args, int);
                printf_putc(c);
                break;
                
            case 's':
                s = va_arg(args, char*);
                if (s == 0) {
                    printf_puts("(null)");
                } else {
                    printf_puts(s);
                }
                break;
                
            case 'd':
            case 'i':
                i = va_arg(args, int);
                printf_putn(i);
                break;
                
            case 'u':
                u = va_arg(args, unsigned int);
                printf_putu(u);
                break;
                
            case 'x':
                u = va_arg(args, unsigned int);
                printf_putx_lower(u, width, zero_pad);
                break;
                
            case 'X':
                u = va_arg(args, unsigned int);
                printf_putx_upper(u, width, zero_pad);
                break;
                
            case 'p':
                p = va_arg(args, void*);
                printf_puts("0x");
                printf_putx_lower((unsigned int)p, 0, 0);
                break;
                
            case '%':
                printf_putc('%');
                break;
                
            case 'n':
                printf_putc('\n');
                break;
                
            default:
                // Unknown format specifier, print as-is
                printf_putc('%');
                printf_putc(*fmt);
                break;
        }
        fmt++;
    }
}

void printf(const char *fmt, ...) {
    va_list args;
    va_start(args, fmt);
    printf_format(fmt, args);
    va_end(args);
}