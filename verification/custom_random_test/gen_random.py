"""Random RV32 program generator for SARV differential testing (vs Spike).

Covers: RV32I, Zmmul (MUL only - no DIV), Zba/Zbb/Zbs/Zbc, Zicond, compressed
(the assembler compresses automatically), loads/stores with heavy aliasing,
forward branches, bounded loops, call/return, and CSR ops (mscratch/mtval/mcause).

Register conventions:  x1 = call link, x29 = loop counter, x30 = data base,
x31 = temp.  Random destinations are x2..x28.  The program ends by storing
x2..x28 and a few CSRs to the signature area (0x80001000), then writes
`tohost` (Spike) and 0x20000000 (RTL testbench end address).
"""
import argparse
import random


def generate(seed, n=300, nocsr=False):
    """Return the assembly source of one random program (deterministic for a given seed)."""
    r = random.Random(seed)

    RR = [f"x{i}" for i in range(2, 29)]
    CR = [f"x{i}" for i in range(8, 16)]  # compressible registers

    R3 = ["add", "sub", "sll", "slt", "sltu", "xor", "srl", "sra", "or", "and",
          "sh1add", "sh2add", "sh3add", "andn", "orn", "xnor", "min", "max", "minu", "maxu",
          "rol", "ror", "bclr", "bext", "binv", "bset", "clmul", "clmulh", "clmulr",
          "czero.eqz", "czero.nez", "mul", "mulh", "mulhsu", "mulhu"]
    RI = ["addi", "slti", "sltiu", "xori", "ori", "andi"]
    SH = ["slli", "srli", "srai", "rori", "bclri", "bexti", "binvi", "bseti"]
    R2 = ["clz", "ctz", "cpop", "sext.b", "sext.h", "zext.h", "rev8", "orc.b"]
    LD = [("lb", 1), ("lbu", 1), ("lh", 2), ("lhu", 2), ("lw", 4)]
    ST = [("sb", 1), ("sh", 2), ("sw", 4)]
    BR = ["beq", "bne", "blt", "bge", "bltu", "bgeu"]
    CSRS = ["mscratch", "mscratch", "mtval", "mcause"]

    out = []
    nlab = [0]


    def R():
        return r.choice(CR) if r.random() < 0.5 else r.choice(RR)


    def imm12():
        return r.choice([0, 1, -1, 2047, -2048, r.randint(-2048, 2047), r.randint(-16, 16)])


    def lab():
        nlab[0] += 1
        return f"L{nlab[0]}"


    def e(s):
        out.append("  " + s)


    def mem_off(size):
        return r.randrange(0, 32, size) if r.random() < 0.8 else r.randrange(0, 256, size)


    def simple():
        k = r.random()
        d = R()
        s1 = d if r.random() < 0.4 else R()
        s2 = R()
        csr = r.choice(CSRS)
        if k < 0.35:
            e(f"{r.choice(R3)} {d}, {s1}, {s2}")
        elif k < 0.50:
            e(f"{r.choice(RI)} {d}, {s1}, {imm12()}")
        elif k < 0.60:
            e(f"{r.choice(SH)} {d}, {s1}, {r.randint(0, 31)}")
        elif k < 0.66:
            e(f"{r.choice(R2)} {d}, {s1}")
        elif k < 0.69:
            e(f"lui {d}, {r.randint(0, 0xfffff)}")
        elif k < 0.71:
            e(f"li {d}, {r.choice([0, 1, -1, 0x7fffffff, -0x80000000, r.randint(-2**31, 2**31 - 1)])}")
        elif k < 0.75:
            if nocsr:
                e(f"add {d}, {s1}, {s2}")
            elif k < 0.73:
                e(f"csrrw {d}, {csr}, {s2}")
            elif k < 0.74:
                e(f"csrrs {d}, {csr}, {s2}")
            else:
                e(f"csrrci {d}, {csr}, {r.randint(0, 31)}")
        elif k < 0.76:
            e(f"zext.b {d}, {s1}")
        elif k < 0.88:
            m, sz = r.choice(LD)
            e(f"{m} {d}, {mem_off(sz)}(x30)")
        else:
            m, sz = r.choice(ST)
            e(f"{m} {s2}, {mem_off(sz)}(x30)")


    def block(depth=0):
        k = r.random()
        if k < 0.70 or depth > 1:
            simple()
        elif k < 0.85:
            l = lab()
            e(f"{r.choice(BR)} {R()}, {R()}, {l}")
            for _ in range(r.randint(0, 4)):
                simple()
            out.append(f"{l}:")
        elif k < 0.88:
            l = lab()
            e(f"j {l}")
            for _ in range(r.randint(0, 2)):
                simple()
            out.append(f"{l}:")
        elif k < 0.93:
            e(f"jal x1, F{r.randint(0, 3)}")
        elif k < 0.95:
            l = lab()
            e(f"la x31, {l}")
            e("jalr x0, 0(x31)")
            e("nop")
            out.append(f"{l}:")
        elif depth > 0:
            simple()  # no nested loops: they would share the x29 counter and never terminate
        else:
            l = lab()
            e(f"li x29, {r.randint(1, 6)}")
            out.append(f"{l}:")
            for _ in range(r.randint(1, 5)):
                block(depth + 1)
            e("addi x29, x29, -1")
            e(f"bnez x29, {l}")


    pre = ["  .option rvc", '.section .init.reset,"ax"', ".globl _start", "_start:",
           "  li x30, 0x80001100",
           "  csrw mscratch, x0", "  csrw mtval, x0", "  csrw mcause, x0"]
    for i in range(1, 29):
        pre.append(f"  li x{i}, {r.choice([0, 1, -1, r.randint(-2**31, 2**31 - 1)])}")
    pre.append("  li x1, 0")

    for _ in range(n):
        block()
    body = out[:]

    post = ["  li x30, 0x80001000", "  li x31, 0", "  li x29, 0", "  li x1, 0"]
    post += [f"  sw x{i}, {4 * i}(x30)" for i in range(2, 29)]
    post += ["  csrr x31, mscratch", "  sw x31, 124(x30)",
             "  csrr x31, mtval", "  sw x31, 0(x30)",
             "  csrr x31, mcause", "  sw x31, 4(x30)",
             "  la x31, tohost", "  li x29, 1", "  sw x29, 0(x31)",
             "  li x31, 0x20000000", "  sw x0, 0(x31)", "1: j 1b"]

    funcs = []
    for k in range(4):
        out.clear()
        for _ in range(r.randint(1, 6)):
            simple()
        funcs += [f"F{k}:"] + out + ["  ret"]

    tail = ['.section .tohost,"aw",@nobits', ".align 6", ".globl tohost", "tohost: .space 8",
            ".globl fromhost", "fromhost: .space 8"]
    return "\n".join(pre + body + post + funcs + tail) + "\n"



def main():
    p = argparse.ArgumentParser()
    p.add_argument("--seed", type=int, required=True)
    p.add_argument("--n", type=int, default=300, help="number of random blocks")
    p.add_argument("--nocsr", action="store_true", help="do not generate CSR instructions")
    p.add_argument("--out", required=True)
    a = p.parse_args()
    open(a.out, "w").write(generate(a.seed, a.n, a.nocsr))


if __name__ == "__main__":
    main()
