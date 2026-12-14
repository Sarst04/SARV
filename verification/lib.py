"""Helpers shared by the random-test and arch-test flows"""
import atexit
import os
import subprocess
import sys


def cpu_jobs():
    v = os.environ.get("JOBS", "").strip()
    return int(v) if v else (os.cpu_count() or 1)


def elf_to_rom_hex(cross, elf, hex_path, sections):
    """Write the ROM image of `elf` as the $readmemh text the RTL instruction memory loads.

    Uses `objcopy -O binary` (load addresses), so the result does not depend on how a given
    binutils version prints .data in verilog output.  `sections` e.g. ['.init', '.text'].
    """
    os.makedirs(os.path.dirname(os.path.abspath(hex_path)), exist_ok=True)
    bin_path = os.path.join(os.path.dirname(os.path.abspath(hex_path)), "..", "rom.bin")
    bin_path = os.path.normpath(bin_path)
    cmd = [cross + "objcopy", "-O", "binary"]
    for s in sections:
        cmd += ["-j", s]
    subprocess.run(cmd + [elf, bin_path], check=True, capture_output=True)
    data = open(bin_path, "rb").read()
    with open(hex_path, "w") as f:
        f.write("@00000000\n")
        for i in range(0, len(data), 16):
            f.write(" ".join("%02X" % b for b in data[i:i + 16]) + "\n")


def elf_to_ram_hex(cross, elf, hex_path, section=".data"):
    """Write the initial image of the data RAM section `section` as $readmemh text (offsets from the section start).

    Returns the image size in bytes.  Used by the riscv-dv flow (tb_verif.v +dmem=): the RAM has no boot copy loop.
    """
    os.makedirs(os.path.dirname(os.path.abspath(hex_path)), exist_ok=True)
    bin_path = os.path.abspath(hex_path) + ".bin"
    subprocess.run([cross + "objcopy", "-O", "binary", "-j", section, elf, bin_path], check=True, capture_output=True)
    data = open(bin_path, "rb").read()
    os.remove(bin_path)
    with open(hex_path, "w") as f:
        f.write("@00000000\n")
        for i in range(0, len(data), 16):
            f.write(" ".join("%02X" % b for b in data[i:i + 16]) + "\n")
    return len(data)


def elf_symbol(cross, elf, name):
    """Address (hex string) of symbol `name` in `elf`, or None."""
    out = subprocess.run([cross + "nm", elf], check=True, capture_output=True, text=True).stdout
    for line in out.splitlines():
        parts = line.split()
        if len(parts) == 3 and parts[2] == name:
            return parts[0]
    return None


def protect_terminal():
    try:
        import termios
        fd = sys.stdin.fileno()
        saved = termios.tcgetattr(fd)
    except Exception:           # not a terminal (CI, redirected stdin), or no termios
        return

    def restore():
        try:
            termios.tcsetattr(fd, termios.TCSADRAIN, saved)
        except Exception:
            pass
    atexit.register(restore)

# pass as `stdin=lib.NOSTDIN` to every subprocess call: children must never see the terminal
NOSTDIN = subprocess.DEVNULL
