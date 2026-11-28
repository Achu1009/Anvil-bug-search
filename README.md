# What Goes Wrong in SystemVerilog: A Bug Study

A study of real, publicly documented RTL bugs, each reduced to a minimal reproducer, grouped into fault classes, and then read against the guarantees of [Anvil](https://github.com/kisp-nus/anvil), the affine-typed, communication-centric HDL from the KISP Lab at NUS.

The question: of the bugs that actually ship in SystemVerilog designs, which would an Anvil type system rule out by construction, which would it only narrow, and which are outside its reach?

**Full write-up:** [`report/bug_study_report.pdf`](report/bug_study_report.pdf) (10 pages)

## Bugs studied

| # | Design | Source | Fault class |
|---|--------|--------|-------------|
| 1 | `axis_xgmii_tx_32` (Ethernet MAC) | verilog-ethernet, commit `f400372b` | Next-state register is computed but never written back |
| 2 | `axis_ram_switch` | verilog-ethernet, commit `c6ecd770e7` | Multiple drivers when a parameter width degenerates to 0 |
| 3 | OpenTitan AES | issue #11431, fix `aa5a0d91a1` | Control strobe skewed against its FSM region (high for two cycles) |
| 4 | OpenTitan KMAC | issue #12996, fix `e567bb31ec` | Data consumed without a complete handshake |
| 5 | OpenTitan HMAC `prim_sha2_pad` | issue #23936, fix `78c26fbfc3` | Unguarded FSM escape transition |
| 6 | STM32 TX FIFO flush (supplementary) | ST erratum ES0334, section 2.16.3 | Control signal skewed against its FSM region |

Every fault class has a second, independent instance (for example Ibex #300, OpenTitan #2527, #10518 and #13363). They are listed in [`sources.md`](sources.md).

## Repository layout

```
report/             the report (PDF, plus Markdown and HTML sources)
reproducers/
  bugN_*/
    buggy.sv        minimal model of the faulty logic
    fixed.sv        identical except at the fix
    tb.sv           self-checking testbench
    sva.sv          assertion that fires on buggy, stays silent on fixed (bugs 3-6)
    run.sh          expects buggy to fail and fixed to pass
run_all.sh          runs every reproducer, SVA check and lint check
search_log.md       how candidates were found, kept and rejected, with reasons
sources.md          URL and issue / commit / errata ID for every claim
```

## Running the reproducers

Requires [Icarus Verilog](https://github.com/steveicarus/iverilog) (`-g2012`) and [Verilator](https://www.veripool.org/verilator/) 5.x.

```
./run_all.sh              # everything
./reproducers/bug1_xgmii_min_count/run.sh   # one bug
```

Expected end of output: `ALL CHECKS AS EXPECTED`. Each reproducer prints `REPRODUCED: buggy fails, fixed passes`. Bugs 3-6 are also checked with Verilator SVA, and bugs 1 and 2 with `verilator --lint-only -Wall` (unused signal on the orphaned register, `MULTIDRIVEN` on the degenerate parameter).

## Findings in brief

| Fault class | Anvil verdict |
|-------------|---------------|
| Multiple drivers (bug 2) | Eliminated by construction: endpoints are unique and affine |
| Consume without handshake (bug 4) | Eliminated for channel-carried data; physical side-channel freshness is not covered |
| Control strobe skewed against FSM (bugs 3, 6) | Reduced, not eliminated |
| Unguarded FSM escape (bug 5) | Reduced, not eliminated |
| Orphaned next-state register (bug 1) | Outside Anvil's reach |

The reasoning for each verdict, and what Anvil cannot reach, is in section 7 of the report.

## Limitations

- The Anvil analysis is on paper. The Anvil compiler was not run against these designs.
- Bugs 3-6 are reproducers of the failure mechanism, not upstream RTL, and were not run against upstream OpenTitan testbenches.
- The five main bugs come from two projects (verilog-ethernet and OpenTitan).
- The erratum was read from a third-party mirror of ST's document; the cause inside ST's IP is not public, so bug 6 models the observable behaviour only.
- The class 4 second instance (verilog-ethernet `axis_gmii_tx`, `b784f23c71`) is inferred from the diff.

See section 8 of the report and `search_log.md` for the full list, including rejected candidates.

## Context

Part 2 of an evaluation of Anvil, carried out for Prof. Umang Mathur, KISP Lab, NUS.
