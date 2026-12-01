#ifndef PRINTF_H
#define PRINTF_H

#include <stdarg.h>
#undef printf

#ifdef __cplusplus
extern "C" {
#endif

void printf(const char *fmt, ...);

#ifdef __cplusplus
}
#endif

#endif