////////////////////////////////////////////////////////////////////////////////
// File       : selftest.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   Runtime self-test covering memory, arithmetic, allocation, traps, and throttling.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! Checks the runtime on the RTL: memory init, arithmetic, heap, traps, throttling.
#![no_std]
#![no_main]

extern crate alloc;

use alloc::{boxed::Box, format, string::String, vec::Vec};
use core::arch::asm;
use core::cell::Cell;
use core::hint::black_box;
use core::ptr::{addr_of, addr_of_mut};
use sarv::interrupt::{self, Interrupt, Mutex};
use sarv::throttle::{self, Stall, UpTo};
use sarv::{clint, csr, println, TrapFrame};

sarv::entry!(main);
sarv::interrupt!(MachineTimer, on_timer);
sarv::exception!(on_exception);

static mut DATA: [u32; 4] = [0x1111_1111, 0x2222_2222, 0x3333_3333, 0x4444_4444];
static mut BSS: [u32; 64] = [0; 64];
static FIRED: Mutex<Cell<u32>> = Mutex::new(Cell::new(0));
static ECALLS: Mutex<Cell<u32>> = Mutex::new(Cell::new(0));

fn on_timer() {
    clint::set_mtimecmp(u64::MAX);
    interrupt::free(|cs| {
        let f = FIRED.borrow(cs);
        f.set(f.get() + 1)
    });
}

fn on_exception(frame: &mut TrapFrame) {
    assert_eq!(csr::mcause(), 11, "unexpected exception");
    frame.mepc += 4;
    interrupt::free(|cs| {
        let e = ECALLS.borrow(cs);
        e.set(e.get() + 1)
    });
}

fn check(name: &str, ok: bool) {
    println!("{} {name}", if ok { "ok  " } else { "FAIL" });
    assert!(ok, "{name}");
}

fn main() -> ! {
    // SAFETY: single-threaded reads before any interrupt is enabled.
    let (data, bss) = unsafe { (addr_of!(DATA).read_volatile(), addr_of_mut!(BSS).read_volatile()) };
    check(".data copied from ROM", data == [0x1111_1111, 0x2222_2222, 0x3333_3333, 0x4444_4444]);
    check(".bss cleared", bss.iter().all(|&w| w == 0));

    let (a, b) = (black_box(123_456_789u32), black_box(1_000u32));
    check("u32 mul/div/rem", a.wrapping_mul(b) == 0xBE99_1A08 && a / b == 123_456 && a % b == 789);
    check("signed div", black_box(-7i32) / black_box(2) == -3 && black_box(-7i32) % black_box(2) == -1);
    let w = black_box(0x0123_4567_89AB_CDEFu64);
    check("u64 mul/div", w / black_box(1000) == 81_985_529_216_486 && (a as u64) * (a as u64) == 15_241_578_750_190_521);
    check("bit ops", black_box(0x00F0_0000u32).leading_zeros() == 8
        && black_box(0x00F0_0000u32).count_ones() == 4
        && black_box(0x1234_5678u32).swap_bytes() == 0x7856_3412);

    let mut v: Vec<u32> = (0..500).rev().collect();
    v.sort_unstable();
    check("Vec and sort", v.iter().enumerate().all(|(i, &x)| i as u32 == x));
    drop(v);
    check("format!", format!("{}-{:#06x}", -42, 255u8) == "-42-0x00ff");
    // Churn the heap; without reuse and coalescing this runs out of memory.
    for i in 0..200usize {
        let small = Box::new([i as u8; 24]);
        let big: Vec<u8> = Vec::with_capacity(4096 + (i % 7) * 64);
        let mut s = String::new();
        s.push_str("sarv");
        assert!(small[0] == i as u8 && big.capacity() >= 4096 && s == "sarv");
    }
    let mut huge: Vec<u8> = Vec::new();
    check("heap reuse and coalescing", huge.try_reserve_exact(16 * 1024).is_ok());
    drop(huge);
    #[repr(align(64))]
    struct Aligned(u8);
    let al = Box::new(Aligned(5));
    check("aligned alloc", &*al as *const Aligned as usize % 64 == 0 && al.0 == 5);

    let s0 = black_box(0xAAu32);
    // SAFETY: ecall traps to on_exception, which skips it.
    unsafe { asm!(".option push", ".option norvc", "ecall", ".option pop") };
    check("ecall exception", interrupt::free(|cs| ECALLS.borrow(cs).get()) == 1 && s0 == 0xAA);

    clint::set_mtimecmp(clint::mtime() + 500);
    interrupt::unmask(Interrupt::MachineTimer);
    // SAFETY: not inside a critical section.
    unsafe { interrupt::enable() };
    let mut sum = 0u32;
    let start = clint::mtime();
    while interrupt::free(|cs| FIRED.borrow(cs).get()) == 0 && clint::mtime() - start < 100_000 {
        sum = black_box(sum.wrapping_add(1));
    }
    check("timer interrupt", interrupt::free(|cs| FIRED.borrow(cs).get()) == 1 && sum > 0);
    interrupt::disable();

    let timed = || {
        let c = csr::mcycle();
        for i in 0..2000u32 {
            black_box(i);
        }
        csr::mcycle() - c
    };
    let full = timed();
    throttle::set(Stall::S12, UpTo::Machine);
    let slow = timed();
    throttle::off();
    println!("     cycles: {full} normal, {slow} throttled 12/24");
    check("throttling", slow > full * 3 / 2);

    println!("SELFTEST PASSED");
    sarv::exit()
}
