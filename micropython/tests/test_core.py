# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : Core language tests.
# Project       : MicroPython on SARV
# =============================================================================
# Core language: calls, exceptions, generators, classes, garbage collector, limits.
import gc


def check(name, cond):
    print("PASS" if cond else "FAIL", name)


def fib(n):
    return n if n < 2 else fib(n - 1) + fib(n - 2)


check("recursion", fib(12) == 144)

n = 0
for i in range(100):
    try:
        try:
            raise ValueError(i)
        finally:
            n += 1
    except ValueError as e:
        n += e.args[0]
check("try/finally", n == 100 + sum(range(100)))


def gen(k):
    for i in range(k):
        yield i * i


check("generator", sum(gen(100)) == 328350)
check("generator expr", sum(x * x for x in range(100)) == 328350)


class Counter:
    def __init__(self):
        self.n = 0

    def inc(self, by=1):
        self.n += by
        return self

    def __len__(self):
        return self.n


check("class", len(Counter().inc().inc(5)) == 6)


def make_adder(k):
    return lambda x: x + k


check("closure", make_adder(3)(4) == 7)

s = "SARV core"
check("str methods", s.lower().split() == ["sarv", "core"] and "".join(reversed(s)) == "eroc VRAS")
check("str format", "{:>6}|{:<4}|{:04d}".format("ab", "c", 42) == "    ab|c   |0042")
check("f-string", f"{3 + 4}-{'x' * 2}" == "7-xx")

d = {str(i): i for i in range(100)}
check("dict", sum(d[k] for k in sorted(d)) == 4950 and len(d) == 100)
check("set", {1, 2, 3} & {2, 3, 4} == {2, 3})
check("sorted", sorted([5, 3, 9, 1], reverse=True) == [9, 5, 3, 1])
check("eval", eval("[c for c in 'sarv'][::-1]") == ["v", "r", "a", "s"])

keep = [str(i) * 3 for i in range(100)]
for i in range(300):
    tmp = [i] * 50
gc.collect()
check("gc keeps live data", all(keep[i] == str(i) * 3 for i in range(100)))
check("gc frees memory", gc.mem_free() > 100000)


def deep(n):
    return deep(n + 1)


try:
    deep(0)
    check("stack limit", False)
except RuntimeError:
    check("stack limit", True)

try:
    bytearray(10 ** 7)
    check("memory error", False)
except MemoryError:
    check("memory error", True)
