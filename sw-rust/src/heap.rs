////////////////////////////////////////////////////////////////////////////////
// File       : heap.rs
// Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
// Created    : 2026-12-24
// Description:
//   First-fit heap allocator with alignment and adjacent-block coalescing.
//
// Revisions:
//   2026-12-24 - Initial release (Sayyid Amirreza Sayyid Torabi)
////////////////////////////////////////////////////////////////////////////////

//! First-fit heap with coalescing, over `_heap_start.._heap_end` from sarv.ld.

extern crate alloc;

use crate::interrupt;
use core::alloc::{GlobalAlloc, Layout};
use core::cell::UnsafeCell;
use core::ptr::null_mut;

/// Header of a free block. Blocks are kept sorted by address.
struct Block {
    size: usize,
    next: *mut Block,
}

/// Every block size and address is a multiple of this.
const UNIT: usize = core::mem::size_of::<Block>();

struct State {
    free: *mut Block,
    ready: bool,
}

struct Heap(UnsafeCell<State>);

// SAFETY: every access happens with interrupts disabled on a single hart.
unsafe impl Sync for Heap {}

#[global_allocator]
static HEAP: Heap = Heap(UnsafeCell::new(State {
    free: null_mut(),
    ready: false,
}));

extern "C" {
    static mut _heap_start: u8;
    static mut _heap_end: u8;
}

fn round_up(value: usize, align: usize) -> usize {
    (value + align - 1) & !(align - 1)
}

unsafe fn init(state: &mut State) {
    let start = round_up(core::ptr::addr_of_mut!(_heap_start) as usize, UNIT);
    let end = core::ptr::addr_of_mut!(_heap_end) as usize & !(UNIT - 1);
    if end > start {
        state.free = start as *mut Block;
        state.free.write(Block {
            size: end - start,
            next: null_mut(),
        });
    }
    state.ready = true;
}

unsafe impl GlobalAlloc for Heap {
    unsafe fn alloc(&self, layout: Layout) -> *mut u8 {
        interrupt::free(|_| unsafe {
            let state = &mut *self.0.get();
            if !state.ready {
                init(state);
            }
            let size = round_up(layout.size().max(1), UNIT);
            let align = layout.align().max(UNIT);
            let mut link: *mut *mut Block = &mut state.free;
            while !(*link).is_null() {
                let block = *link;
                let start = block as usize;
                let end = start + (*block).size;
                let user = round_up(start, align);
                if user <= end && end - user >= size {
                    let mut next = (*block).next;
                    // Keep the tail, then the alignment gap, as free blocks.
                    if end - (user + size) > 0 {
                        let tail = (user + size) as *mut Block;
                        tail.write(Block { size: end - (user + size), next });
                        next = tail;
                    }
                    if user > start {
                        (*block).size = user - start;
                        (*block).next = next;
                    } else {
                        *link = next;
                    }
                    return user as *mut u8;
                }
                link = &mut (*block).next;
            }
            null_mut()
        })
    }

    unsafe fn dealloc(&self, ptr: *mut u8, layout: Layout) {
        interrupt::free(|_| unsafe {
            let state = &mut *self.0.get();
            let freed = ptr as *mut Block;
            let size = round_up(layout.size().max(1), UNIT);

            let mut prev: *mut Block = null_mut();
            let mut next = state.free;
            while !next.is_null() && next < freed {
                prev = next;
                next = (*next).next;
            }

            freed.write(Block { size, next });
            if !next.is_null() && freed as usize + size == next as usize {
                (*freed).size += (*next).size;
                (*freed).next = (*next).next;
            }
            if prev.is_null() {
                state.free = freed;
            } else if prev as usize + (*prev).size == freed as usize {
                (*prev).size += (*freed).size;
                (*prev).next = (*freed).next;
            } else {
                (*prev).next = freed;
            }
        })
    }
}
