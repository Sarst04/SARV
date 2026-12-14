#!/usr/bin/env python3
"""Shared Spike/SARV trace parsing for the SARV riscv-dv flow."""

import re
import subprocess
import time
from pathlib import Path

SPIKE_COMMIT_RE = re.compile(
    r"^core\s+0:\s+\d+\s+(0x[0-9a-fA-F]+)\s+\((0x[0-9a-fA-F]+)\)(.*)$"
)
SPIKE_GPR_RE = re.compile(r"\bx(\d+)\s+0x([0-9a-fA-F]+)")
SPIKE_MEM_RE = re.compile(
    r"\bmem\s+(0x[0-9a-fA-F]+)\s+(0x[0-9a-fA-F]+)\b"
)
RTL_GPR_RE = re.compile(r"^RW\s+x(\d+)\s+([0-9a-fA-F]{8})$")
TOHOST_ADDRESS_RE = re.compile(
    r"\bTB_TOHOST:\s*address\s*=\s*(0x[0-9a-fA-F]+)", re.IGNORECASE
)
TOHOST_RUNTIME_RE = re.compile(
    r"\bTB_TOHOST:\s*address\s*=\s*(0x[0-9a-fA-F]+)\s+"
    r"value\s*=\s*(0x[0-9a-fA-F]+)", re.IGNORECASE
)


class TraceError(RuntimeError):
    """Raised when a trace is incomplete or malformed."""


def parse_int(value):
    """Parse ELF symbol values (bare nm values are hexadecimal)."""
    if isinstance(value, int):
        return value
    text = str(value).strip()
    if text.lower().startswith("0x"):
        return int(text, 16)
    # lib.elf_symbol commonly returns the raw hexadecimal value from nm.
    return int(text, 16)


def decode_spike_commit(line, tohost_address):
    """Decode one Spike --log-commits line.

    Returns ("write", (rd, value, pc, insn)), ("tohost", value, pc, insn),
    or None. A nonzero write to tohost is the RISC-V test completion event;
    value 1 means pass and other nonzero values mean test failure.
    """
    match = SPIKE_COMMIT_RE.match(line.strip())
    if not match:
        return None

    pc, insn, tail = match.groups()
    mem = SPIKE_MEM_RE.search(tail)
    if mem:
        address = int(mem.group(1), 16)
        value = int(mem.group(2), 16) & 0xFFFFFFFF
        if address == tohost_address and value != 0:
            return ("tohost", value, pc, insn)

    gpr = SPIKE_GPR_RE.search(tail)
    if gpr:
        rd = int(gpr.group(1))
        value = int(gpr.group(2), 16) & 0xFFFFFFFF
        if rd != 0:
            return ("write", (rd, value, pc, insn))
    return None


def read_spike_writes(spike_path, tohost_address):
    """Read Spike GPR commits only up to its nonzero tohost store."""
    writes = []
    completion = None
    for line in Path(spike_path).read_text(errors="replace").splitlines():
        decoded = decode_spike_commit(line, tohost_address)
        if decoded is None:
            continue
        if decoded[0] == "tohost":
            completion = decoded[1:]
            break
        writes.append(decoded[1])

    if completion is None:
        raise TraceError(
            "Spike trace has no nonzero store to tohost 0x%08x" % tohost_address
        )
    return writes, completion


def run_spike_until_tohost(args, cwd, spike_path, tohost_address,
                           timeout_seconds=120, stdin=subprocess.DEVNULL):
    """Run Spike and terminate it as soon as it commits a nonzero tohost store.

    Spike's test success code jumps to a loop. Waiting for Spike to exit therefore
    hangs/timeouts even though the test has completed. This routine tails its
    output file while Spike runs, parses commits in order, and stops at tohost.

    Returns (writes, completion, error). completion is (value, pc, insn).
    """
    spike_path = Path(spike_path)
    writes = []
    completion = None
    pending = b""
    offset = 0
    deadline = time.monotonic() + timeout_seconds

    def consume(raw_line):
        nonlocal completion
        line = raw_line.decode("utf-8", errors="replace")
        decoded = decode_spike_commit(line, tohost_address)
        if decoded is None:
            return
        if decoded[0] == "tohost":
            completion = decoded[1:]
        else:
            writes.append(decoded[1])

    try:
        # Unbuffered parent file handle; the child writes directly to this file.
        with spike_path.open("wb", buffering=0) as log:
            proc = subprocess.Popen(
                args, cwd=cwd, stdin=stdin, stdout=log, stderr=subprocess.STDOUT
            )
            try:
                while True:
                    with spike_path.open("rb") as reader:
                        reader.seek(offset)
                        chunk = reader.read()
                    if chunk:
                        offset += len(chunk)
                        pending += chunk
                        while b"\n" in pending:
                            raw_line, pending = pending.split(b"\n", 1)
                            consume(raw_line)
                            if completion is not None:
                                break

                    if completion is not None:
                        proc.terminate()
                        try:
                            proc.wait(timeout=2)
                        except subprocess.TimeoutExpired:
                            proc.kill()
                            proc.wait()
                        return writes, completion, None

                    return_code = proc.poll()
                    if return_code is not None:
                        if pending:
                            consume(pending)
                            pending = b""
                        if completion is not None:
                            return writes, completion, None
                        return writes, None, (
                            "Spike exited with status %d before writing tohost" % return_code
                        )

                    if time.monotonic() >= deadline:
                        proc.terminate()
                        try:
                            proc.wait(timeout=2)
                        except subprocess.TimeoutExpired:
                            proc.kill()
                            proc.wait()
                        return writes, None, (
                            "Spike timed out after %d seconds without a tohost store" %
                            timeout_seconds
                        )
                    time.sleep(0.01)
            finally:
                if proc.poll() is None:
                    proc.kill()
                    proc.wait()
    except OSError as exc:
        return writes, None, "could not launch/read Spike: %s" % exc


def read_rtl_writes(dut_path):
    """Read the SARV testbench's RW records, preserving their printed order.

    Do not truncate at TB_PASS: the final preceding instruction can still be
    reported by the RTL trace monitor after the tohost message due to pipeline
    writeback/monitor scheduling.
    """
    writes = []
    for line in Path(dut_path).read_text(errors="replace").splitlines():
        match = RTL_GPR_RE.match(line.strip())
        if match:
            rd = int(match.group(1))
            value = int(match.group(2), 16) & 0xFFFFFFFF
            if rd != 0:
                writes.append((rd, value))
    return writes


def check_dut_completion(dut_path, expected_tohost):
    """Validate the testbench completion report and return its tohost value."""
    log = Path(dut_path).read_text(errors="replace")
    if re.search(r"\bTB_TIMEOUT\b", log):
        raise TraceError("SARV testbench reported TB_TIMEOUT")
    if re.search(r"\bTB_FAIL\b", log):
        raise TraceError("SARV testbench reported TB_FAIL")
    if not re.search(r"^\s*TB_PASS\b", log, re.MULTILINE):
        raise TraceError("SARV testbench did not report TB_PASS")

    addresses = [int(x, 16) for x in TOHOST_ADDRESS_RE.findall(log)]
    if not addresses:
        raise TraceError("DUT log has no TB_TOHOST address report")
    if any(address != expected_tohost for address in addresses):
        raise TraceError(
            "DUT TB_TOHOST address does not match ELF symbol: expected 0x%08x, got %s" %
            (expected_tohost, ", ".join("0x%08x" % x for x in addresses))
        )

    runtime = TOHOST_RUNTIME_RE.findall(log)
    if not runtime:
        raise TraceError("DUT log has no TB_TOHOST runtime value report")
    runtime_values = []
    for address_text, value_text in runtime:
        address = int(address_text, 16)
        value = int(value_text, 16) & 0xFFFFFFFF
        if address != expected_tohost:
            raise TraceError("DUT runtime tohost address is 0x%08x, expected 0x%08x" %
                             (address, expected_tohost))
        runtime_values.append(value)
    if runtime_values[-1] != 1:
        raise TraceError("DUT tohost value is 0x%08x, expected success value 1" %
                         runtime_values[-1])
    return runtime_values[-1]


def find_unsupported_access_fault(spike_path, tohost_address):
    """Retain SARV's existing platform skip heuristic, limited to test execution."""
    for line in Path(spike_path).read_text(errors="replace").splitlines():
        match = SPIKE_COMMIT_RE.match(line)
        if not match:
            continue
        _, insn_text, tail = match.groups()
        decoded = decode_spike_commit(line, tohost_address)
        if decoded is not None and decoded[0] == "tohost":
            break
        insn = int(insn_text, 16)
        # CSRRS rd, mcause, x0. Keep the original unsupported access-fault skip.
        if (insn & 0xFFFFF07F) == 0x34202073:
            write = SPIKE_GPR_RE.search(tail)
            if write and int(write.group(2), 16) in (1, 5, 7):
                return True
    return False


def compare_writes(spike_writes, rtl_writes):
    """Compare the two GPR write traces exactly (no normalisation of any kind).

    Return (first_difference_index, reason), or (None, None) on equality.
    """
    common = min(len(spike_writes), len(rtl_writes))
    for index in range(common):
        spike_rd, spike_value = spike_writes[index][0:2]
        rtl_rd, rtl_value = rtl_writes[index]

        if (spike_rd, spike_value) != (rtl_rd, rtl_value):
            return index, "register/value differs"
    if len(spike_writes) != len(rtl_writes):
        return common, "trace length differs"
    return None, None


def format_mismatch(spike_writes, rtl_writes, index, window=4):
    """Build a compact, useful mismatch context."""
    lines = ["First GPR trace difference at write #%d:" % index]
    start = max(0, index - window)
    end = min(max(len(spike_writes), len(rtl_writes)), index + window + 1)
    for i in range(start, end):
        if i < len(spike_writes):
            rd, value, pc, insn = spike_writes[i]
            expected = "pc=%s insn=%s x%d=%08x" % (pc, insn, rd, value)
        else:
            expected = "<no Spike write>"
        if i < len(rtl_writes):
            rd, value = rtl_writes[i]
            actual = "x%d=%08x" % (rd, value)
        else:
            actual = "<no SARV write>"
        marker = "-->" if i == index else "   "
        lines.append("%s #%d Spike: %-39s | SARV: %s" %
                     (marker, i, expected, actual))
    lines.append("Trace sizes: Spike=%d SARV=%d" %
                 (len(spike_writes), len(rtl_writes)))
    return lines

# Final architectural state (interrupt tests).  With asynchronous interrupts the two instruction streams differ by
# the interrupt handler, so the traces cannot be compared write by write; the state at the end of the program must
# still be identical: the last value written to every GPR and the contents of the riscv-dv data pages.

def last_writes(writes):
    """{rd: value of the last write} of a GPR write list (entries start with (rd, value))."""
    regs = {}
    for entry in writes:
        regs[entry[0]] = entry[1]
    return regs


def read_spike_stores(spike_path, tohost_address):
    """[(address, value, size_in_bytes)] of every store Spike committed before its nonzero tohost store."""
    stores = []
    for line in Path(spike_path).read_text(errors="replace").splitlines():
        match = SPIKE_COMMIT_RE.match(line.strip())
        if not match:
            continue
        mem = SPIKE_MEM_RE.search(match.group(3))
        if not mem:
            continue
        address = int(mem.group(1), 16)
        digits = len(mem.group(2)) - 2        # Spike prints a store value with 2 hex digits per byte
        value = int(mem.group(2), 16)
        if address == tohost_address and value != 0:
            break
        stores.append((address, value, digits // 2))
    return stores


def spike_memory_window(image, ram_base, stores, begin, end):
    """Initial RAM `image` (bytes) with the Spike stores applied; returns the bytes of [begin, end)."""
    ram = bytearray(image)
    for address, value, size in stores:
        offset = address - ram_base
        if 0 <= offset and offset + size <= len(ram):
            ram[offset:offset + size] = (value & ((1 << (8 * size)) - 1)).to_bytes(size, "little")
    return bytes(ram[begin - ram_base:end - ram_base])


def read_signature_words(path):
    """Words of a TB/Spike signature file (one 8-digit hex word per line) as little-endian bytes."""
    data = bytearray()
    for line in Path(path).read_text().split():
        data += int(line, 16).to_bytes(4, "little")
    return bytes(data)


def read_hex_image(path):
    """Bytes of a `lib.elf_to_ram_hex` file (@00000000 then hex bytes)."""
    data = bytearray()
    for line in Path(path).read_text().splitlines():
        if line.startswith("@") or not line.strip():
            continue
        data += bytes(int(x, 16) for x in line.split())
    return bytes(data)


def read_irq_summary(dut_path):
    """(pulses, taken) from the TB_IRQ summary line of a DUT log, or None."""
    match = re.search(r"^TB_IRQ: pulses=(\d+) taken=(\d+)", Path(dut_path).read_text(errors="replace"), re.MULTILINE)
    return (int(match.group(1)), int(match.group(2))) if match else None
