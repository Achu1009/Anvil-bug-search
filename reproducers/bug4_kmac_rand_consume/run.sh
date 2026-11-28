#!/usr/bin/env bash
# Builds and runs the testbench against buggy.sv (expected FAIL) and fixed.sv (expected PASS).
set -u; cd "$(dirname "$0")"; mkdir -p build; ok=0
for v in buggy fixed; do
  iverilog -g2012 -o build/$v.vvp tb.sv $v.sv || exit 2
  out=$(vvp build/$v.vvp); echo "[$v] $(echo "$out" | grep RESULT)"; echo "$out" | grep -v RESULT | sed 's/^/    /'
  case $v in buggy) echo "$out" | grep -q "RESULT: FAIL" && ok=$((ok+1));; fixed) echo "$out" | grep -q "RESULT: PASS" && ok=$((ok+1));; esac
done
[ $ok -eq 2 ] && echo "REPRODUCED: buggy fails, fixed passes" || { echo "NOT REPRODUCED"; exit 1; }
