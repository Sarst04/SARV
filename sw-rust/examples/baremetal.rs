////////////////////////////////////////////////////////////////////////////////
// File       : baremetal.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Bare-metal arithmetic, bitwise, memory, and matrix workloads.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! Rust port of sw/baremetal/main.c, with cycle and instruction counts.
#![no_std]
#![no_main]

use core::hint::black_box;
use sarv::{csr, println};

sarv::entry!(main);

fn int_arithmetic(iterations: u32) -> i32 {
    let (mut a, mut b, mut c, mut d, mut result) = (1i32, 2i32, 3i32, 4i32, 0i32);
    for _ in 0..black_box(iterations) {
        result = result.wrapping_add(a * b + c.checked_div(d).unwrap_or(0) + (a ^ b));
        a = (a + 1) & 0xFF;
        b = (b + 3) & 0xFF;
        c = (c + 5) & 0xFF;
        d = (d + 7) & 0xFF;
    }
    result
}

fn bitwise_ops(iterations: u32) -> u32 {
    let (mut x, mut y, mut result) = (0x1234_5678u32, 0x9ABC_DEF0u32, 0u32);
    for _ in 0..black_box(iterations) {
        result = result.wrapping_add((x & y) | (!x & y));
        x = x.rotate_left(1);
        y = y.rotate_left(3);
    }
    result
}

fn memory_bandwidth(iterations: u32) -> u32 {
    let mut array = [0u32; 100];
    for (i, v) in array.iter_mut().enumerate() {
        *v = i as u32;
    }
    let array = black_box(array);
    (0..iterations).fold(0u32, |sum, i| {
        let index = i.wrapping_mul(1_103_515_245).wrapping_add(12_345) % array.len() as u32;
        sum.wrapping_add(array[index as usize])
    })
}

fn hash_workload(iterations: u32) -> u32 {
    let mut table = [0u32; 64];
    for (i, entry) in table.iter_mut().enumerate() {
        let mut crc = i as u32;
        for _ in 0..8 {
            crc = if crc & 1 != 0 { (crc >> 1) ^ 0xEDB8_8320 } else { crc >> 1 };
        }
        *entry = crc;
    }
    let data: [u32; 128] = core::array::from_fn(|i| (i as u32).wrapping_mul(0x9E37_79B1));
    let mut crc = u32::MAX;
    for i in 0..black_box(iterations) {
        for byte in data[i as usize % 128].to_le_bytes() {
            crc = table[((crc ^ byte as u32) & 0x3F) as usize] ^ (crc >> 8);
        }
    }
    crc
}

fn matrix_multiply(iterations: u32) -> i32 {
    const N: usize = 8;
    let a: [[i16; N]; N] = core::array::from_fn(|i| core::array::from_fn(|j| (i * j + 1) as i16));
    let b: [[i16; N]; N] = core::array::from_fn(|i| core::array::from_fn(|j| (i + j + 2) as i16));
    let mut c = [[0i32; N]; N];
    for _ in 0..iterations / 10 {
        let (a, b) = (black_box(&a), black_box(&b));
        for i in 0..N {
            for k in 0..N {
                for j in 0..N {
                    c[i][j] += a[i][k] as i32 * b[k][j] as i32;
                }
            }
        }
    }
    c[N - 1][N - 1]
}

fn measure<T: core::fmt::LowerHex>(name: &str, f: impl FnOnce() -> T) {
    let (c0, i0) = (csr::mcycle(), csr::minstret());
    let result = black_box(f());
    let (cycles, instret) = (csr::mcycle() - c0, csr::minstret() - i0);
    println!("{name:<18} result={result:08x} cycles={cycles:<7} instructions={instret}");
}

fn main() -> ! {
    println!("This is a baremetal Test from SARV (Rust)");
    measure("int_arithmetic", || int_arithmetic(100));
    measure("bitwise_ops", || bitwise_ops(100));
    measure("memory_bandwidth", || memory_bandwidth(100));
    measure("hash_workload", || hash_workload(10));
    measure("matrix_multiply", || matrix_multiply(10));
    sarv::exit()
}
