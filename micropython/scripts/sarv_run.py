#!/usr/bin/env python3
# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : Launch the SARV simulator.
# Project       : MicroPython on SARV
# =============================================================================
# Run MicroPython in the SARV simulator.
#   sarv_run.py                  Interactive REPL (Ctrl-D exits)
#   sarv_run.py script.py        Run a Python script
#   sarv_run.py -c "print(1+1)"  Run a command
# Build the firmware and simulator first with: make -C micropython firmware sim

import argparse
import os
import subprocess
import sys
import threading

from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_SIM = ROOT / "hw" / "build" / "hw" / "obj_dir" / "tb"
DEFAULT_HEX = ROOT / "sim" / "instruction.hex"

RAW_BANNER = b"raw REPL; CTRL-B to exit\r\n>OK"
SIM_END = b"\n Simulation Ended by Writing in End Address"


class SimError(Exception):
    pass


def check_files(sim=DEFAULT_SIM, hexfile=DEFAULT_HEX):
    if not Path(sim).is_file():
        raise SimError(f"simulator not found: {sim}\n  build it with: make -C micropython sim")
    if not Path(hexfile).is_file():
        raise SimError(f"firmware not found: {hexfile}\n  build it with: make -C micropython firmware")


def _partial_suffix(buf, marker):
    for n in range(min(len(buf), len(marker) - 1), 0, -1):
        if marker.startswith(buf[-n:]):
            return n
    return 0


class _Newlines:
    def __init__(self):
        self.cr = False

    def __call__(self, data):
        if self.cr:
            data = b"\r" + data
            self.cr = False
        if data.endswith(b"\r"):
            data = data[:-1]
            self.cr = True
        return data.replace(b"\r\n", b"\n")


def run_script(source, timeout=None, out=None, err=None, sim=DEFAULT_SIM, hexfile=DEFAULT_HEX):
    """Run source through the raw REPL. Returns (status, reason)."""
    sim = str(Path(sim).resolve())
    hexfile = str(Path(hexfile).resolve())
    check_files(sim, hexfile)
    out = out or (lambda data: None)
    err = err or (lambda data: None)

    proc = subprocess.Popen(
        [sim], cwd=str(ROOT), stdin=subprocess.PIPE,
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, bufsize=0
    )
    payload = b"\x01" + source.encode() + b"\x04" + b"\x02\x04"

    def feed():
        try:
            proc.stdin.write(payload)
            proc.stdin.close()
        except (BrokenPipeError, OSError):
            pass

    threading.Thread(target=feed, daemon=True).start()

    timed_out = []
    timer = None
    if timeout:
        def kill():
            timed_out.append(True)
            proc.kill()
        timer = threading.Timer(timeout, kill)
        timer.start()

    HEADER, OUT, ERR, DONE = range(4)
    state, buf, errtext = HEADER, b"", b""
    ended_early = False
    norm_out, norm_err = _Newlines(), _Newlines()

    try:
        while True:
            chunk = os.read(proc.stdout.fileno(), 65536)
            if not chunk:
                break
            buf += chunk
            progress = True
            while progress and state != DONE:
                progress = False
                if state == HEADER:
                    index = buf.find(RAW_BANNER)
                    if index >= 0:
                        buf = buf[index + len(RAW_BANNER):]
                        state, progress = OUT, True
                    else:
                        buf = buf[-len(RAW_BANNER):]
                elif state == OUT:
                    end = buf.find(b"\x04")
                    sim_end = buf.find(SIM_END)
                    if sim_end >= 0 and (end < 0 or sim_end < end):
                        out(norm_out(buf[:sim_end]))
                        buf, state, ended_early = b"", DONE, True
                    elif end >= 0:
                        out(norm_out(buf[:end]))
                        buf, state, progress = buf[end + 1:], ERR, True
                    else:
                        keep = _partial_suffix(buf, SIM_END)
                        out(norm_out(buf[:-keep] if keep else buf))
                        buf = buf[-keep:] if keep else b""
                elif state == ERR:
                    end = buf.find(b"\x04")
                    if end >= 0:
                        errtext += buf[:end]
                        err(norm_err(buf[:end]))
                        buf, state = b"", DONE
                    else:
                        errtext += buf
                        err(norm_err(buf))
                        buf = b""
            if state == DONE:
                break
    finally:
        if timer:
            timer.cancel()
        try:
            proc.kill()
        except OSError:
            pass
        proc.wait()

    if timed_out:
        return 3, f"timeout after {timeout} s"
    if state == DONE and ended_early:
        return 0, "simulation ended by the program"
    if state != DONE:
        return 2, "the simulator ended before the program finished"
    return (1, "exception") if errtext.strip() else (0, "ok")


def run_repl(sim=DEFAULT_SIM, hexfile=DEFAULT_HEX):
    sim = str(Path(sim).resolve())
    hexfile = str(Path(hexfile).resolve())
    check_files(sim, hexfile)
    saved = None
    if sys.stdin.isatty():
        import termios
        saved = termios.tcgetattr(sys.stdin)
        attr = termios.tcgetattr(sys.stdin)
        attr[0] &= ~termios.ICRNL
        attr[3] &= ~(termios.ICANON | termios.ECHO)
        attr[6][termios.VMIN], attr[6][termios.VTIME] = 1, 0
        termios.tcsetattr(sys.stdin, termios.TCSANOW, attr)
    try:
        return subprocess.call([sim], cwd=str(ROOT))
    finally:
        if saved is not None:
            import termios
            termios.tcsetattr(sys.stdin, termios.TCSANOW, saved)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("script", nargs="?", help="Python file (default: interactive REPL)")
    ap.add_argument("-c", dest="command", help="run Python code")
    ap.add_argument("--timeout", type=float, help="wall-clock timeout")
    ap.add_argument("--sim", default=str(DEFAULT_SIM), help="simulator binary")
    ap.add_argument("--hex", dest="hexfile", default=str(DEFAULT_HEX), help="firmware image")
    args = ap.parse_args()

    try:
        if args.script is None and args.command is None:
            return run_repl(args.sim, args.hexfile)
        source = args.command
        if source is None:
            with open(args.script, encoding="utf-8") as file:
                source = file.read()
        status, reason = run_script(
            source, args.timeout,
            out=lambda data: (sys.stdout.buffer.write(data), sys.stdout.buffer.flush()),
            err=lambda data: (sys.stderr.buffer.write(data), sys.stderr.buffer.flush()),
            sim=args.sim, hexfile=args.hexfile,
        )
        if status not in (0, 1):
            print(f"sarv_run: {reason}", file=sys.stderr)
        return status
    except SimError as exc:
        print(f"sarv_run: {exc}", file=sys.stderr)
        return 2
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    sys.exit(main())
