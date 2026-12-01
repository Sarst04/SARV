#include "printf.h"
#include <stdint.h>

#define END     ((volatile int*)0x20000000)


#define ARRAY_SIZE        100
void int_arithmetic(int iterations) {
    volatile int a = 1, b = 2, c = 3, d = 4, result = 0;
    for (int i = 0; i < iterations; i++) {
        result += a * b + c / d + (a ^ b);
        a = (a + 1) & 0xFF;
        b = (b + 3) & 0xFF;
        c = (c + 5) & 0xFF;
        d = (d + 7) & 0xFF;
    }
}
void bitwise_ops(int iterations) {
    volatile uint32_t x = 0x12345678, y = 0x9ABCDEF0, result = 0;
    for (int i = 0; i < iterations; i++) {
        result += (x & y) | (~x & y);
        x = (x << 1) | (x >> 31);
        y = (y << 3) | (y >> 29);
    }
}
void memory_bandwidth(int iterations) {
    static volatile int array[ARRAY_SIZE];
    volatile int sum = 0;
    
    // Initialize
    for (int i = 0; i < ARRAY_SIZE; i++) {
        array[i] = i;
    }
    
    for (uint32_t i = 0; i < (uint32_t)iterations; i++) {
        uint32_t index =  (i * UINT32_C(1103515245) + UINT32_C(12345)) % ARRAY_SIZE;

        sum += array[index];
    }
}


uint32_t crc32_table[64];

void init_crc_table() {
    for (int i = 0; i < 64; i++) {
        uint32_t crc = i;
        for (int j = 0; j < 8; j++) {
            if (crc & 1)
                crc = (crc >> 1) ^ 0xEDB88320;
            else
                crc >>= 1;
        }
        crc32_table[i] = crc;
    }
}
void hash_workload(int iterations) {
    static uint32_t data[128];
    uint32_t crc = 0xFFFFFFFF;
    
    // Initialize data
    for (int i = 0; i < 128; i++) {
        data[i] = i * 0x9E3779B1;
    }
    
    for (int iter = 0; iter < iterations; iter++) {
        uint32_t val = data[iter % 128];
        crc = crc32_table[(crc ^ (val & 0xFF)) & 0x3F] ^ (crc >> 8);
        crc = crc32_table[(crc ^ ((val >> 8) & 0xFF)) & 0x3F] ^ (crc >> 8);
        crc = crc32_table[(crc ^ ((val >> 16) & 0xFF)) & 0x3F] ^ (crc >> 8);
        crc = crc32_table[(crc ^ ((val >> 24) & 0xFF)) & 0x3F] ^ (crc >> 8);
    }
}

#define MAT_SIZE 8
void int_matrix_multiply(int iterations) {
    static int16_t A[MAT_SIZE][MAT_SIZE];
    static int16_t B[MAT_SIZE][MAT_SIZE];
    static int32_t C[MAT_SIZE][MAT_SIZE];
    
    // Initialize matrices
    for (int i = 0; i < MAT_SIZE; i++) {
        for (int j = 0; j < MAT_SIZE; j++) {
            A[i][j] = (i * j + 1) & 0x7FFF;
            B[i][j] = (i + j + 2) & 0x7FFF;
            C[i][j] = 0;
        }
    }
    
    for (int iter = 0; iter < iterations / 10; iter++) {
        // Matrix multiplication
        for (int i = 0; i < MAT_SIZE; i++) {
            for (int k = 0; k < MAT_SIZE; k++) {
                int32_t aik = A[i][k];
                for (int j = 0; j < MAT_SIZE; j++) {
                    C[i][j] += aik * B[k][j];
                }
            }
        }
    }
}

int main() {
    printf("This is a baremetal Test from SARV \n");
    int_arithmetic(100);
    bitwise_ops(100);
    memory_bandwidth(100);
    hash_workload(10);
    int_matrix_multiply(10);
    *END = 1;
    return 0;
}