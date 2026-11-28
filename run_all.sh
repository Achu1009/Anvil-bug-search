#!/usr/bin/env bash
# Runs all five reproducers (iverilog), the class-level SVA checks (Verilator --assert) and the lint checks.
# Requires: iverilog, verilator >= 5.
cd "$(dirname "$0")/reproducers" || exit 2
fail=0
echo "##### 1. Reproducers: buggy must FAIL, fixed must PASS"
for d in bug*/; do d=${d%/}; echo "=== $d"; ./$d/run.sh || fail=1; done
echo; echo "##### 2. Class-level SVA checks (bugs 3-6): must fire on buggy, stay silent on fixed"
for d in bug3_aes_clear_strobe bug4_kmac_rand_consume bug5_sha2_pad_escape bug6_stm32_txfifo_flush; do
  for v in buggy fixed; do
    o=$(mktemp -d)
    verilator --binary --assert --timing -Wno-fatal -Wno-lint -Wno-style --top-module tb -Mdir "$o" \
      $d/tb.sv $d/$v.sv $d/sva.sv >"$o/build.log" 2>&1 || { echo "build failed: $d $v"; fail=1; continue; }
    if "$o/Vtb" 2>&1 | grep -q "Assertion failed"; then r=FIRED; else r=silent; fi
    echo "[$d/$v] SVA: $r"
    { [ $v = buggy ] && [ $r = FIRED ]; } || { [ $v = fixed ] && [ $r = silent ]; } || fail=1
  done
done
echo; echo "##### 3. Lint checks (bugs 1-2)"
echo "[bug1 buggy] $(verilator --lint-only -Wall --top-module dut bug1_xgmii_min_count/buggy.sv 2>&1 | grep -c 'UNUSEDSIGNAL.*min_next') x UNUSEDSIGNAL on min_next (expected 1)"
echo "[bug1 fixed] $(verilator --lint-only -Wall --top-module dut bug1_xgmii_min_count/fixed.sv 2>&1 | grep -c 'UNUSEDSIGNAL.*min_next') x UNUSEDSIGNAL on min_next (expected 0)"
for v in buggy fixed; do
  echo "[bug2 $v] $(verilator --lint-only -Wall -GS_COUNT=2 -GS_ID_WIDTH=0 --top-module dut bug2_ram_switch_tid/$v.sv 2>&1 | grep -c '^%Warning-MULTIDRIVEN') x MULTIDRIVEN (expected $([ $v = buggy ] && echo 1 || echo 0))"
done
echo; [ $fail -eq 0 ] && echo "ALL CHECKS AS EXPECTED" || { echo "SOME CHECKS DID NOT BEHAVE AS EXPECTED"; exit 1; }
