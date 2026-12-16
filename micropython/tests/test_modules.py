# =============================================================================
# Author(s)     : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created       : 2026-12-16
# Description   : Library module tests.
# Project       : MicroPython on SARV
# =============================================================================
def check(name, cond):
    print("PASS" if cond else "FAIL", name)


import json

data = {"name": "sarv", "ext": ["m", "c", "b"], "ok": True, "n": None, "x": 1.5}
check("json roundtrip", json.loads(json.dumps(data)) == data)
check("json parse", json.loads('{"a": [1, 2, {"b": null}]}') == {"a": [1, 2, {"b": None}]})

import re

m = re.match(r"(\w+)@(\w+)\.com", "user@example.com")
check("re match", m is not None and m.group(1) == "user" and m.group(2) == "example")
check("re search", re.search(r"\d+", "abc 123 def").group(0) == "123")
check("re sub", re.sub(r"\s+", " ", "a   b \t c") == "a b c")

import struct

check("struct", struct.pack("<HI", 0x1234, 0xAABBCCDD) == b"\x34\x12\xdd\xcc\xbb\xaa"
      and struct.unpack(">HH", b"\x00\x01\x00\x02") == (1, 2) and struct.calcsize("<BHI") == 7)

import array

a = array.array("i", [1, 2, 3])
a.append(4)
check("array", sum(a) == 10 and len(a) == 4 and array.array("B", b"\x01\x02")[1] == 2)

import collections

dq = collections.deque((), 3)
for i in range(5):
    dq.append(i)
check("deque", list(dq) == [2, 3, 4])
Point = collections.namedtuple("Point", ("x", "y"))
check("namedtuple", Point(1, 2).y == 2)
od = collections.OrderedDict()
od["b"], od["a"] = 1, 2
check("ordereddict", list(od) == ["b", "a"])

import binascii

check("binascii", binascii.hexlify(b"\x01\xff") == b"01ff" and binascii.unhexlify("01ff") == b"\x01\xff")
check("bytes hex", b"\xde\xad".hex() == "dead" and bytes.fromhex("beef") == b"\xbe\xef")

import heapq

h = []
for v in (5, 1, 4, 2, 3):
    heapq.heappush(h, v)
check("heapq", [heapq.heappop(h) for _ in range(5)] == [1, 2, 3, 4, 5])

import random

random.seed(1)
vals = [random.getrandbits(8) for _ in range(20)]
random.seed(1)
check("random seed", vals == [random.getrandbits(8) for _ in range(20)] and all(0 <= v < 256 for v in vals))
check("random range", all(1 <= random.randint(1, 6) <= 6 for _ in range(50)))

import sys

check("sys", sys.platform == "sarv" and sys.implementation.name == "micropython")
