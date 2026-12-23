#!/usr/bin/env python3
################################################################################
# File       : prepare.py
# Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created    : 2026-12-23
# Description:
#   Builds the riscv-formal work tree and generates the jobs.
#
# Revisions:
#   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
################################################################################

"""Build the riscv-formal work tree for SARV under formal/build/.

hw/ is never modified: the RTL is concatenated into build/.../rtl.sv and the
RVFI hooks are inserted into that copy.
"""
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
RTL = HERE.parent / "hw" / "rtl" / "SARV"
BUILD = HERE / "build"
RVF = BUILD / "riscv-formal"
CORE = RVF / "cores" / "sarv"
RVF_REPO = "https://github.com/YosysHQ/riscv-formal"
RVF_COMMIT = "c992aa61fdfe0846c5ed90324c596202a1c69b76"


def patch(text, anchor, new, where):
    """Replace exactly one occurrence of `anchor`; fail loudly if the RTL moved."""
    if text.count(anchor) != 1:
        sys.exit(f"prepare.py: anchor {anchor!r} found {text.count(anchor)} times in {where}")
    return text.replace(anchor, new)


def ifdef(body):
    return f"\n`ifdef RISCV_FORMAL\n{body}\n`endif\n"


def patch_fetch(t):
    t = patch(t, "output wire [31:0] \tnextPC_F_o",
              "output wire [31:0] \tnextPC_F_o" + ifdef("\t,output wire [31:0] rvf_insn_raw"), "FetchStage.v")
    head, tail = t.split("module fetch_stage", 1)
    tail = tail.replace("endmodule", ifdef("\tassign rvf_insn_raw = instructionMemoryData;") + "endmodule", 1)
    return head + "module fetch_stage" + tail


# port suffix -> (width, expression inside CSR_unit)
CSR_TAPS = {
    "priv": (2, "curPriv"),
    "raiseInterrupt": (1, "raiseInterrupt"),
    "ecall": (1, "ecall"),
    "ebreak": (1, "ebreak"),
    "mstatus": (32, "mstatusData"),
    "mtvec": (32, "mtvecData"),
    "mscratch": (32, "mscratchData"),
    "mepc": (32, "mepcData"),
    "mcause": (32, "mcauseData"),
    "mtval": (32, "mtvalData"),
    "mcycle": (64, "{mcyclehData, mcycleData}"),
    "minstret": (64, "{minstrethData, minstretData}"),
    "mstatus_we": (1, "mstatusEn | sstatusEn"),
    "mtvec_we": (1, "mtvecEn"),
    "mscratch_we": (1, "mscratchEn"),
    "mepc_we": (1, "mepcEn"),
    "mcause_we": (1, "mcauseEn"),
    "mtval_we": (1, "mtvalEn"),
    "mcycle_we": (2, "{mcyclehEn, mcycleEn}"),
    "minstret_we": (2, "{minstrethEn, minstretEn}"),
}


def patch_csr(t):
    anchor = "output wire [31:0] \tPCTarget_C_o"
    ports = "".join(f"\n\t,output wire [{w - 1}:0] rvf_{n}" for n, (w, _) in CSR_TAPS.items())
    t = patch(t, anchor, anchor + ifdef(ports), "CSRUnit.v")
    assigns = "\n".join(f"\tassign rvf_{n} = {e};" for n, (_, e) in CSR_TAPS.items())
    return patch(t, "endmodule", ifdef(assigns) + "endmodule", "CSRUnit.v")


def patch_top(t):
    ports = "\n".join(f"\t,output wire {w}rvfi_{n}" for w, n in (
        ("", "valid"), ("[63:0] ", "order"), ("[31:0] ", "insn"), ("", "trap"), ("", "halt"), ("", "intr"),
        ("[1:0] ", "mode"), ("[1:0] ", "ixl"), ("[4:0] ", "rs1_addr"), ("[4:0] ", "rs2_addr"),
        ("[31:0] ", "rs1_rdata"), ("[31:0] ", "rs2_rdata"), ("[4:0] ", "rd_addr"), ("[31:0] ", "rd_wdata"),
        ("[31:0] ", "pc_rdata"), ("[31:0] ", "pc_wdata"), ("[31:0] ", "mem_addr"), ("[3:0] ", "mem_rmask"),
        ("[3:0] ", "mem_wmask"), ("[31:0] ", "mem_rdata"), ("[31:0] ", "mem_wdata")))
    for csr in ("mstatus", "mtvec", "mscratch", "mepc", "mcause", "mtval", "mcycle", "minstret"):
        w = 63 if csr in ("mcycle", "minstret") else 31
        body = "\n".join(f"\t,output wire [{w}:0] rvfi_csr_{csr}_{s}" for s in ("rmask", "wmask", "rdata", "wdata"))
        ports += f"\n`ifdef RISCV_FORMAL_CSR_{csr.upper()}\n{body}\n`endif"

    anchor = "output wire\t[ 4:0] atomicOpcode\n);"
    t = patch(t, anchor, "output wire\t[ 4:0] atomicOpcode" + ifdef(ports) +
              ");\n`include \"sarv_rvfi_wires.vh\"", "SARV.v")

    anchor = ".nextPC_F_o(nextPC_F_o)\n\t);"
    t = patch(t, anchor, ".nextPC_F_o(nextPC_F_o)" + ifdef("\t\t,.rvf_insn_raw(rvf_insn_F)") + "\t);", "SARV.v")

    anchor = ".PCTarget_C_o(PCTarget_C_o_A_i)\n\t);"
    conns = "\n".join(f"\t\t,.rvf_{n}(rvf_{n})" for n in CSR_TAPS)
    t = patch(t, anchor, ".PCTarget_C_o(PCTarget_C_o_A_i)" + ifdef(conns) + "\t);", "SARV.v")

    return patch(t, "\nendmodule", "\n`include \"sarv_rvfi.vh\"\nendmodule", "SARV.v")


PATCHES = {"Fetch/FetchStage.v": patch_fetch, "CSRUnit/CSRUnit.v": patch_csr, "SARV.v": patch_top}
ALTOPS = {"Multipication/Multipication1.v", "Multipication/Multipication2.v"}


def build_rtl():
    parts = []
    for path in sorted(RTL.rglob("*.v")):
        rel = path.relative_to(RTL).as_posix()
        if rel in ALTOPS:
            continue
        text = path.read_text().replace("\r\n", "\n")
        if rel in PATCHES:
            text = PATCHES[rel](text)
        parts.append(f"// ---- hw/rtl/SARV/{rel}\n{text}\n")
    parts.append((HERE / "rtl" / "mul_altops.v").read_text())
    text = "\n".join(parts)
    for name in ("sarv_rvfi_wires.vh", "sarv_rvfi.vh"):
        text = patch(text, f'`include "{name}"', (HERE / "rvfi" / name).read_text(), "rtl.sv")
    return text


def patch_riscv_formal():
    """csrc_inc forgets the shadowed write on every cycle without a CSR read, so
    "write, other instruction, read" fails on a correct core. Forget it only
    when a new read replaces the shadow."""
    path = RVF / "checks" / "rvfi_csrc_inc_check.sv"
    old = """				csr_written = 0;
				if (csr_read_valid && csr_insn_under_test) begin
"""
    new = """				if (csr_read_valid && csr_insn_under_test) begin
					csr_written = 0;
"""
    path.write_text(patch(path.read_text(), old, new, path.name))


def main():
    if not RVF.exists():
        subprocess.run(["git", "clone", "-q", RVF_REPO, str(RVF)], check=True)
    subprocess.run(["git", "-C", str(RVF), "checkout", "-q", "-f", RVF_COMMIT], check=True)
    patch_riscv_formal()

    CORE.mkdir(parents=True, exist_ok=True)
    (CORE / "rtl.sv").write_text(build_rtl())
    for name in ("wrapper.sv", "checks.cfg"):
        shutil.copy(HERE / name, CORE / name)
    for prop in (HERE / "props").glob("*.sv"):
        shutil.copy(prop, RVF / "checks" / prop.name)
    subprocess.run([sys.executable, str(HERE / "gen_insns.py"), str(RVF)], check=True)
    subprocess.run([sys.executable, "../../checks/genchecks.py"], cwd=CORE, check=True,
                   stdout=subprocess.DEVNULL)

    # Extra checks reuse the generated pc_fwd job with a different checker.
    checks = CORE / "checks"
    job = (checks / "pc_fwd_ch0.sby").read_text()
    for name in ("sarv_intr", "sarv_instret", "sarv_warl"):
        (checks / f"{name}.sby").write_text(job.replace("pc_fwd", name).replace("pc_fwd_ch0", name))
    # pc_fwd again, with code that does not change under the core's feet.
    text = job.replace("`define RISCV_FORMAL\n", "`define RISCV_FORMAL\n`define SARV_STABLE_IMEM\n")
    (checks / "sarv_pc_fwd_stable.sby").write_text(text)
    # genchecks has no per-check [defines] for csrw: add it to the jobs.
    for path in checks.glob("csrw_*.sby"):
        path.write_text(patch(path.read_text(), "`define RISCV_FORMAL\n",
                              "`define RISCV_FORMAL\n`define SARV_CSRW\n", path.name))
    # csrw cannot express read-only bits: sarv_warl replaces it for these.
    for csr in ("mstatus", "mtvec", "mepc"):
        (checks / f"csrw_{csr}_ch0.sby").unlink()
    # Memory consistency: the riscv-formal checker is instantiated by wrapper.sv.
    for name in ("imem", "dmem"):
        text = job.replace("pc_fwd_ch0", f"{name}_ch0").replace("pc_fwd", "sarv_mem")
        text = text.replace("`define RISCV_FORMAL\n",
                            f"`define RISCV_FORMAL\n`define SARV_{name.upper()}_CHECK\n")
        text = text.replace("/checks/rvfi_sarv_mem_check.sv\n",
                            f"/checks/rvfi_sarv_mem_check.sv\n{RVF}/checks/rvfi_{name}_check.sv\n")
        (checks / f"{name}_ch0.sby").write_text(text)
    print(f"checks generated in {checks}")


if __name__ == "__main__":
    main()
