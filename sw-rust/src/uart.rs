////////////////////////////////////////////////////////////////////////////////
// File       : uart.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   UART input/output and formatted-printing support.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! UART (hw/models/UART/uart.v) and the `print!` / `println!` macros.

use core::fmt;

const DATA: *mut u32 = 0x1000_0000 as *mut u32;
const STATUS: *const u32 = 0x1000_0004 as *const u32;

pub fn write_byte(byte: u8) {
    // SAFETY: fixed UART data register.
    unsafe { DATA.write_volatile(byte as u32) }
}

/// Wait for one received byte. In simulation this waits for stdin, and the
/// simulation ends at end of input.
pub fn read_byte() -> u8 {
    // SAFETY: fixed UART registers.
    unsafe {
        while STATUS.read_volatile() & 1 == 0 {}
        DATA.read_volatile() as u8
    }
}

/// Read up to a newline (not included) or until `buf` is full.
pub fn read_line(buf: &mut [u8]) -> &[u8] {
    let mut len = 0;
    while len < buf.len() {
        match read_byte() {
            b'\r' | b'\n' => break,
            c => {
                buf[len] = c;
                len += 1;
            }
        }
    }
    &buf[..len]
}

/// The UART as a `core::fmt::Write` sink.
pub struct Uart;

impl fmt::Write for Uart {
    fn write_str(&mut self, s: &str) -> fmt::Result {
        s.bytes().for_each(write_byte);
        Ok(())
    }
}

#[doc(hidden)]
pub fn _print(args: fmt::Arguments) {
    let _ = fmt::Write::write_fmt(&mut Uart, args);
}

#[macro_export]
macro_rules! print {
    ($($arg:tt)*) => { $crate::uart::_print(::core::format_args!($($arg)*)) };
}

#[macro_export]
macro_rules! println {
    () => { $crate::print!("\n") };
    ($($arg:tt)*) => {{
        $crate::print!($($arg)*);
        $crate::print!("\n");
    }};
}
