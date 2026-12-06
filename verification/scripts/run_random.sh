#!/usr/bin/env bash
# For each seed: generate a random program, run it on Spike (golden model) and on the RTL,
# compare the signatures.   Env (set by the Makefile):
#   CROSS ISA SPIKE TB VER_DIR BUILD_DIR SEEDS SEED0 NINSTR NOCSR KEEP [DUT_TIMEOUT SIM_TICKS]
set -u
: "${CROSS:?}" "${ISA:?}" "${SPIKE:?}" "${TB:?}" "${VER_DIR:?}" "${BUILD_DIR:?}"
SEEDS=${SEEDS:-200}; SEED0=${SEED0:-1}; NINSTR=${NINSTR:-300}; NOCSR=${NOCSR:-0}; KEEP=${KEEP:-0}
DUT_TIMEOUT=${DUT_TIMEOUT:-120}; SIM_TICKS=${SIM_TICKS:-20000000}
GEN_FLAGS=""; [ "$NOCSR" = "1" ] && GEN_FLAGS="--nocsr"
CC="${CROSS}gcc -march=$ISA -mabi=ilp32 -nostdlib -nostartfiles"

run_seed() {            # returns 0 pass, 1 mismatch, 2 tool/generator error, 3 spike error, 4 rtl error
	local s=$1 d="$BUILD_DIR/random/seed$1"
	mkdir -p "$d/sim"; cd "$d" || return 2
	python3 "$VER_DIR/scripts/gen_random.py" --seed "$s" --n "$NINSTR" $GEN_FLAGS --out test.S || return 2
	$CC -T "$VER_DIR/ld/dut.ld"   test.S -o dut.elf   2>asm.err || { echo "seed$s: assemble error (see $d/asm.err)"; return 2; }
	$CC -T "$VER_DIR/ld/spike.ld" test.S -o spike.elf 2>>asm.err || { echo "seed$s: assemble error (see $d/asm.err)"; return 2; }
	${CROSS}objcopy -O verilog -j .init -j .text dut.elf sim/instruction.hex

	timeout 60 "$SPIKE" --isa="$ISA" -m0x80000000:0x20000 --pc=0x80010000 \
		+signature=spike_sig.txt +signature-granularity=4 spike.elf >spike.out 2>&1
	[ -s spike_sig.txt ] || { echo "seed$s: Spike produced no signature (see $d/spike.out)"; return 3; }

	timeout "$DUT_TIMEOUT" "$TB" +sig=dut_sig.txt +timeout="$SIM_TICKS" >dut.out 2>&1
	grep -q TB_TIMEOUT dut.out && { echo "seed$s: RTL watchdog timeout (see $d/dut.out)"; return 4; }
	[ -s dut_sig.txt ] || { echo "seed$s: RTL produced no signature (see $d/dut.out)"; return 4; }

	cmp -s <(head -n 128 spike_sig.txt) dut_sig.txt && return 0
	echo "seed$s: MISMATCH  (word N = register xN; words 0/1/31 = mtval/mcause/mscratch)  dir: $d"
	paste -d' ' <(head -n 128 spike_sig.txt) dut_sig.txt | \
		awk '$1!=$2{printf "    word %3d: spike=%s rtl=%s\n", NR-1, $1, $2; if(++n>=8){print "    ..."; exit}}'
	return 1
}

pass=0; fail=0; err=0; bad=""
for ((s=SEED0; s<SEED0+SEEDS; s++)); do
	( run_seed "$s" ); rc=$?
	case $rc in
		0) pass=$((pass+1)); [ "$KEEP" = "1" ] || rm -rf "$BUILD_DIR/random/seed$s" ;;
		1) fail=$((fail+1)); bad="$bad $s" ;;
		*) err=$((err+1));   bad="$bad $s" ;;
	esac
done
echo "random: $pass passed, $fail mismatched, $err errors  (seeds $SEED0..$((SEED0+SEEDS-1)), $NINSTR blocks, nocsr=$NOCSR)"
[ -n "$bad" ] && echo "failing seeds:$bad   (re-run one: make random SEED0=<n> SEEDS=1 KEEP=1)"
[ $fail -eq 0 ] && [ $err -eq 0 ]
