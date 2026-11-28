# Bug Study: What Goes Wrong in SystemVerilog

Exploratory Anvil Project, Part 2. Five documented bugs, their mechanisms, the classes they belong to, and how far Anvil's type system reaches. All sources accessed 2026-11-11. Every reproducer in this report was compiled and run (`run_all.sh`); none of them is verbatim upstream RTL. Second instances for each class were checked against their sources (Sections 1 to 5), and a silicon erratum is added as a supplementary case (Section 6).

## 0. Summary

| # | Design (domain) | Source (primary) | Fault class | Reproduced |
|---|---|---|---|---|
| 1 | `axis_xgmii_tx_32`, 10G Ethernet MAC TX | verilog-ethernet commit `f400372b1c` | Orphaned next-state register | yes |
| 2 | `axis_ram_switch`, Ethernet stream switch | verilog-ethernet commit `c6ecd770e7` | Multiple drivers from a degenerate parameter | yes |
| 3 | AES control FSM, crypto | OpenTitan issue #11431, fix `aa5a0d91a1` | Control signal skewed against its FSM region | yes |
| 4 | KMAC Keccak round, crypto | OpenTitan issue #12996, fix `e567bb31ec` | Advance or consume without valid | yes |
| 5 | `prim_sha2_pad` in HMAC, crypto | OpenTitan issue #23936, fix `78c26fbfc3` | Unguarded FSM escape transition | yes |
| S | STM32F76x/F77x Ethernet MAC (supplementary) | Errata ES0334 Rev 6, section 2.16.3 | Control signal skewed against its FSM region | model of documented behaviour |

How the sourcing rules are met. All five come from issue trackers or git history (rule: at least 3). All five have a compiled and run reproducer with a buggy and a fixed version (rule: at least 2). Bugs 1, 3, 4 and 5 are in an Ethernet MAC and crypto blocks, which are neither a CPU nor an AXI component (rule: at least 1); bug 2 sits in an AXI-Stream switch, so I do not rely on it for that rule. There are five distinct classes (rule: at least 3). None is in the exclusion list. Rejected candidates and the reasons are in `search_log.md`; the five were chosen from fourteen considered.

What the reproducers are. The upstream modules are hundreds of lines. Each reproducer keeps the exact fault mechanism, and the names of the signals involved, and drops everything else. For bugs 3, 4 and 5 the reproducer is a model of the control logic as I understood it from the fix diff and the issue text, not a copy. Where the fix touched more than the model captures, the section says so.

**What I verified and what I inferred.** Mechanisms were read from the fix diffs (bugs 1, 2) or from diff plus commit message and issue text (bugs 3 to 5). For bug 1 I also read the parent revision of the file and confirmed that nothing assigns the register. Statements about why a bug survived are inference from the mechanism unless a quote from the source is given; no upstream document describes how most of them escaped testing.

## 1. Bug 1: orphaned next-state register in the 10G MAC transmitter

### 1.1 Instance

`axis_xgmii_tx_32`, from alexforencich/verilog-ethernet. Fix commit `f400372b1c333efef806178cc94a49dec1cf378f`, 2024-01-15, "Add missing assign to frame_min_count_reg". https://github.com/alexforencich/verilog-ethernet/commit/f400372b1c333efef806178cc94a49dec1cf378f

The module serialises an AXI-Stream frame onto a 32-bit XGMII link and, when padding is enabled, pads frames shorter than the Ethernet minimum.

### 1.2 Mechanism and minimal reproducer

The design uses the usual `_reg` / `_next` pattern: a combinational block computes `frame_min_count_next`, and a clocked block copies each `_next` into its `_reg`. At the parent revision (`b22db1d2d2`) `frame_min_count_reg` is declared with an initial value of 0 (line 147), `frame_min_count_next` is loaded with `MIN_FRAME_LENGTH-4-CTRL_WIDTH` (line 301) and decremented (lines 341 to 344 and 402 to 406), and the padding decision reads the register (line 364: `if (ENABLE_PADDING && frame_min_count_reg)`). No statement of the form `frame_min_count_reg <= ...` exists. The register therefore stays at its initial 0, the padding branch is never taken, and frames shorter than the minimum leave as runts. The fix is the single line `frame_min_count_reg <= frame_min_count_next;` in the clocked block.

```systemverilog
// Reduced from verilog-ethernet axis_xgmii_tx_32 (commit f400372b1c parent).
// MAC TX that pads short frames to MIN_LEN beats. 'min_reg' counts beats still owed.
module dut #(parameter MIN_LEN = 4)(
  input clk, rst, s_valid, s_last,
  output reg done, output reg [7:0] len);
  reg [7:0] min_reg = 0, min_next, cnt = 0;
  reg busy = 0, pad = 0;
  always @* begin
    min_next = min_reg;
    if (!busy && !s_valid) min_next = MIN_LEN - 1;
    else if (min_reg != 0)  min_next = min_reg - 1;
  end
  always @(posedge clk) begin
    done <= 0;
    // BUG: no 'min_reg <= min_next;' -- the register is computed but never latched
    if (rst) begin busy <= 0; pad <= 0; cnt <= 0; end
    else if (pad) begin
      cnt <= cnt + 1;
      if (min_reg == 0) begin pad <= 0; busy <= 0; done <= 1; len <= cnt + 1; cnt <= 0; end
    end else if (s_valid) begin
      busy <= 1; cnt <= cnt + 1;
      if (s_last) begin
        if (min_reg != 0) pad <= 1;
        else begin busy <= 0; done <= 1; len <= cnt + 1; cnt <= 0; end
      end
    end
  end
endmodule
```

Companion testbench `reproducers/bug1_xgmii_min_count/tb.sv` sends a 1-beat frame (must come out as 4) and a 6-beat frame (must stay 6). Buggy: `on-wire length 1, expected 4`, RESULT: FAIL. Fixed: RESULT: PASS. The fixed file differs by one line.

### 1.3 Survival analysis

The stuck value is 0, which is a legal value, so there is no X and no simulator warning. The defect is visible only for frames shorter than the minimum, with padding enabled. Any test that sends full-size frames passes. The structure is correct on every line that exists: the combinational logic is right, the consumer is right, and what is wrong is a statement that is absent. A reviewer reading the always block sees nothing odd because there is nothing to see. This is inference; the commit message gives no account of how the omission was found.

### 1.4 General class and second instance

**Orphaned next-state register**: a value is computed and consumed, but never latched. Invariant: every register that is read has a reachable assignment that can change it, that is, for each `X_next` that is computed there is an `X <= X_next` on every path where `X_next` can differ from `X`.

Second instance (verified at source): Ibex #300, https://github.com/lowRISC/ibex/issues/300, fix commit `3c01f7d9e3` (2019-09-11, "Controller: fix `nmi_mode` default assignment"). The one-line diff changes `nmi_mode_d = 1'b0;` to `nmi_mode_d = nmi_mode_q;`, and the commit message says the register "is continuously cleared and set again, and the core can never handle the NMI". This is the same invariant failing from the other side: next-state logic that cannot retain the value the design depends on (a wrong default instead of a missing assignment), so I read the class as "orphaned or non-retaining next-state register". Note that the root cause in the RTL is the default assignment; the exclusion list summarises this issue by its symptom (level-sensitive NMI re-detected).

### 1.5 Detection and cost

Lint: Verilator `-Wall` reports `UNUSEDSIGNAL` on `min_next` for the buggy file and nothing for the fixed file (`run_all.sh`, section 3). That is a real catch, but the rule is indirect: it fires because the computed value feeds nothing. It also fires on any genuinely unused signal, and the same `-Wall` run emits unrelated `PROCASSINIT` and `DECLFILENAME` warnings that someone must triage.

A sharper class rule: for every signal named `*_next`, require exactly one `*_reg <= *_next` in a clocked block. Cost: it depends on the naming convention, which this repo applies consistently; it is not a general rule for designs that do not follow `_reg` / `_next`.

Formal: assert that the register can change, for example a cover property `cover property (min_reg != 0)` under a short-frame assumption. An unreachable cover is the signature of an orphaned register. Cost: needs an assumption about legal traffic to make the cover reachable, and it checks one register per property.

## 2. Bug 2: multiple drivers from a zero-width parameter

### 2.1 Instance

`axis_ram_switch`, verilog-ethernet. Fix commit `c6ecd770e7`, 2024-01-26, "Fix spurious multi-driven net issue in axis_ram_switch when S_ID_WIDTH = 0". https://github.com/alexforencich/verilog-ethernet/commit/c6ecd770e7

The module is a switch that stores AXI-Stream frames in RAM and routes them to several outputs. One command bus (`int_cmd_tid`) carries the per-input TID fields.

### 2.2 Mechanism and minimal reproducer

Per-input values are packed into one vector at stride `S_ID_WIDTH`: `assign int_cmd_tid[m*S_ID_WIDTH +: S_ID_WIDTH_INT] = cmd_tid_reg;` inside a generate loop over inputs `m`. With `S_ID_WIDTH = 0` the stride is 0 and `S_ID_WIDTH_INT` is forced to 1 (a zero-width register is not legal), so every generate instance drives bit 0 of the same net. The fix wraps the assign in `if (ID_ENABLE && S_ID_WIDTH > 0)`.

```systemverilog
// Reduced from verilog-ethernet axis_ram_switch (parent of commit c6ecd770e7).
// Per-slave TID regs are packed into one vector at stride S_ID_WIDTH. With S_ID_WIDTH=0
// the stride is 0, so every generate instance drives the same bit(s).
module dut #(parameter S_COUNT = 2, S_ID_WIDTH = 0)(
  input  [S_COUNT-1:0] tid_in,
  output               tid_bit0);
  localparam S_ID_WIDTH_INT = S_ID_WIDTH > 0 ? S_ID_WIDTH : 1;
  wire [S_COUNT*S_ID_WIDTH-1:0] int_cmd_tid;
  genvar m;
  generate for (m = 0; m < S_COUNT; m = m + 1) begin : slave
    reg [S_ID_WIDTH_INT-1:0] cmd_tid_reg;
    always @* cmd_tid_reg = tid_in[m];
    // BUG: unconditional, although the field is zero bits wide when S_ID_WIDTH == 0
    assign int_cmd_tid[m*S_ID_WIDTH +: S_ID_WIDTH_INT] = cmd_tid_reg;
  end endgenerate
  assign tid_bit0 = int_cmd_tid[0];
endmodule
```

Testbench `tb.sv`: with `S_ID_WIDTH=0` and two inputs holding 1 and 0, the net resolves to X in iverilog (contention); the fixed version leaves the unused field undriven, which the test accepts. Buggy: FAIL. Fixed: PASS.

Honesty note on severity. The commit calls the net "spurious": the field is unused when IDs are disabled, so I expect no functional failure. This is a structural defect (a multi-driven net), not a behavioural one, and the reproducer demonstrates the contention, not a wrong output.

### 2.3 Survival analysis

The fault exists only in one corner of the parameter space (`S_ID_WIDTH = 0`); default configurations never instantiate it. In my reproducer simulation shows an X on a signal nobody reads. The zero-stride declaration `[S_COUNT*0-1:0]` elaborates to the range `[-1:0]`, which the tools accept (Verilator flags only a style warning for it). The contention is caught only by a check for multiple drivers on the elaborated design, so that check has to run at this parameter value.

### 2.4 General class and second instance

**Multiple drivers from a degenerate parameter**: elaboration with an extreme parameter value collapses an index expression so distinct drivers overlap. Invariant: after elaboration, every net bit has exactly one driver, for every legal parameter value.

Second instance (verified at source): OpenTitan #2527, https://github.com/lowRISC/opentitan/issues/2527, fix commit `2a2dfe6d1551a33967bceb5f1242cb09ebbcb725` (2020-06-19, "[usbuart] Fix driver conflict"). VCS reported `Error-[ICSD] Illegal combination of structural drivers ... "cio_usb_dp_en_o" is driven by multiple structural drivers` (quoted from the issue). The diff renames the targets of `assign cio_usb_dp_o = cio_oe;` and `assign cio_usb_dn_o = cio_oe;` to `cio_usb_dp_en_o` and `cio_usb_dn_en_o`. The mechanism differs (a wrong target name rather than a collapsed index) but the invariant is the same, one driver per net. The maintainer also notes that an earlier commit (`5c323ef52e`) had tried to fix the conflict and "I made a typo which introduced another driver conflict in the same commit", which shows the class surviving one fix attempt.

### 2.5 Detection and cost

Lint: Verilator reports `MULTIDRIVEN` on the buggy file (one warning) and none on the fixed file. Cost: it has to be run once per parameter corner, so the lint run multiplies by the number of corner values; the fixed file still produces `UNDRIVEN` and `UNUSEDSIGNAL` warnings for the legitimately unused field, which is the false-positive price. A parameter sweep over {0, 1, max} for every width parameter is a cheap, general way to apply the check.

## 3. Bug 3: internal strobe outlives the FSM region that raised it (AES)

### 3.1 Instance

OpenTitan AES, `hw/ip/aes/rtl/aes_control_fsm.sv`. Issue #11431, "AES starts encryption without being fully configured!" (closed 2022-05-19), https://github.com/lowRISC/opentitan/issues/11431. Fix commit `aa5a0d91a11b3776b98e3b71e1f7d90a690d9599`, 2022-03-24, "[aes] Fix clearing of data input registers" (the issue lists further related commits).

The control FSM runs a cipher in automatic mode: it should start once all four data-input words have been written.

### 3.2 Mechanism and minimal reproducer

Quoting the commit message: "the write enable for the data input registers was set for two clock cycles when clearing the registers. This caused the data_in_qe_i signals used for status tracking to be high during the first clock cycle when back in IDLE. As a result, the AES unit would immediately start when running in automatic operation." The fix forces `data_in_we_o = 1'b0` after the first clear cycle and also clears the tracker (`data_in_new_d`) on `key_iv_data_in_clear_we`.

The reproducer models one data word and a two-cycle clear. The tracker is held at 0 outside IDLE, but a strobe registered in the last clear cycle shows up in the first IDLE cycle and sets it. My model captures the first change (the two-cycle write enable); it does not model the second (the extra tracker clear), which is defence in depth in the real fix.

```systemverilog
// Reduced from OpenTitan aes_control_fsm (issue 11431; fix aa5a0d91a1).
// Clearing the data-in registers takes two cycles (C0, C1). In automatic mode the unit starts
// as soon as the 'new data written' tracker is set. The tracker is held at 0 outside IDLE.
module dut(input clk, rst, clear, wr, output reg started);
  localparam IDLE = 0, C0 = 1, C1 = 2;
  reg [1:0] st = IDLE; reg we_q = 0, new_q = 0;
  // BUG: write-enable for the clear is high for BOTH clear cycles
  wire we  = (st == C0) || (st == C1);
  wire qe  = wr | we_q;                       // write strobe as seen by status tracking
  wire new_d = (st != IDLE) ? 1'b0 : (new_q | qe);
  always @(posedge clk) begin
    if (rst) begin st <= IDLE; we_q <= 0; new_q <= 0; started <= 0; end
    else begin
      we_q <= we; new_q <= new_d;
      case (st)
        IDLE: begin if (clear) st <= C0; if (new_q) started <= 1; end
        C0:   st <= C1;
        C1:   st <= IDLE;
      endcase
    end
  end
endmodule
```

Testbench: clear with no data written; the unit must not start (buggy: it does, FAIL). A genuine software write must still start it (both pass this half), so the fix is not just "never start".

### 3.3 Survival analysis

The issue was reported from a DV run of the `aes_clear` test with a fixed random seed (the `dvsim` command is in the issue), not found by review. The trigger needs automatic mode, a clear operation, and the interaction of the clear with a partially written register set, a corner a directed test is unlikely to hit; random testing with a spec-derived check ("must not start before all data is written") found it. The bug is in the relation between two signals one cycle apart, so each signal looks correct alone.

### 3.4 General class and second instance

**Control signal skewed against its FSM region** (originally named "internal strobe outliving its FSM region"): a strobe, status bit or command is effective in a cycle that is off by one from the FSM region it belongs to, so a consumer in the neighbouring region misreads it. Invariant: a control indication is effective in exactly the cycles of the region it describes.

Second instances. (a) A different design, from silicon: the STM32F76x/F77x Ethernet erratum ES0334 section 2.16.3, treated in Section 6: a flush command exactly one cycle after a MAC status event is lost. (b) Same IP, different instance: OpenTitan #10518, fix `c25d4fa1fc` (2022-02-03): the AES `idle` status bit was asserted while a PRNG reseed was about to start, so a following register write collided with the start and was lost; the commit also notes that `idle_o` "was one clock cycle off". In all three a control indication is effective in a cycle that is off by one from the region it describes.

### 3.5 Detection and cost

The SVA in `reproducers/bug3_aes_clear_strobe/sva.sv`:

```systemverilog
a_strobe_scope: assert property (@(posedge clk) disable iff (rst)
    ($past(st) != 0 && st == 0) |-> !we_q);
```

It fires on the buggy version and is silent on the fixed one (`run_all.sh`, section 2). Cost: runtime overhead is negligible in simulation and the property is small for bounded model checking. Its limit is that it needs the strobe and the FSM region named, so it must be written per FSM; there is no automatic extraction. A broader rule, "every hardware-generated strobe is low in the cycle after its generating state exits", can be stamped out for each strobe, and false positives arise where a strobe is designed to span states.

## 4. Bug 4: advancing and consuming without a valid input (KMAC)

### 4.1 Instance

OpenTitan KMAC, `hw/ip/kmac/rtl/keccak_round.sv`. Issue #12996, "Used entropy data when rand entropy is not ready" (closed 2022-06-06), https://github.com/lowRISC/opentitan/issues/12996. Fix commit `e567bb31ec996c3d5767df2dbf15a165c51215ff`, 2022-06-02, "[kmac] Only compute Phase2Cycle2 if fresh randomness is available".

KMAC's Keccak core uses masked (domain-oriented) multipliers that need fresh randomness every round to avoid side-channel leakage.

### 4.2 Mechanism and minimal reproducer

State `StPhase2Cycle2` unconditionally moved to `StPhase2Cycle3` and asserted `keccak_rand_consumed`, on the assumption that randomness was always available; the commit message says the assumption came from an earlier implementation that remasked from intermediate results. The issue reports the symptom: with `fast_process` and EDN entropy, `rand_consumed_i` was high while `rand_valid_o` was low, caught by an assertion in `kmac_entropy`. The fix gates the transition on `rand_valid_i` and otherwise holds the state. The RTL comment in the fix says what goes wrong: "stale entropy is paired with fresh data or vice versa. This could lead to undesired SCA leakage."

```systemverilog
// Reduced from OpenTitan keccak_round (issue 12996; fix e567bb31ec).
// StPhase2Cycle2 must pair the second lane halves with FRESH randomness (DOM masking).
module dut(input clk, rst, go, rand_valid_i, output reg consumed, output reg [1:0] st);
  localparam IDLE = 0, C1 = 1, C2 = 2, C3 = 3;
  reg [1:0] st_d;
  always @* begin
    st_d = st; consumed = 0;
    case (st)
      IDLE: if (go) st_d = C1;
      C1:   st_d = C2;
      C2: begin  // BUG: advances and consumes randomness without checking rand_valid_i
        consumed = 1; st_d = C3;
      end
      C3:   st_d = IDLE;
    endcase
  end
  always @(posedge clk) st <= rst ? IDLE : st_d;
endmodule
```

Testbench: entropy is late; checks that `consumed` is never high while `rand_valid_i` is low. Buggy: `consumed=1 while rand_valid=0`, FAIL. Fixed: PASS.

### 4.3 Survival analysis

My inference is that the digest is unaffected, because masking is designed to cancel whatever mask value is used, so a known-answer test would pass; I did not verify this against the OpenTitan testbench. The fault is a security property (masks reused or misaligned), not a functional one. It was seen only because a design assertion on the entropy interface existed and a regression hit a configuration where entropy was late. A tool that checks only outputs is structurally unable to see it.

### 4.4 General class and second instance

**Advance or consume without a complete handshake**: a state machine takes a step that depends on an input and acknowledges it, without qualifying the step with the full handshake (valid, and ready where the receiver drives one). Invariant: no state advance or consume on a partial handshake; for the KMAC round, `consume implies valid`.

Second instance (inferred from the diff): verilog-ethernet `axis_gmii_tx`, commit `b784f23c71495280a7588416a5014e2e6a6edb74` (2024-01-29, "Fix wait end state in GMII TX", empty message body). The diff changes `s_axis_tready_next = 1'b0;` to `!s_axis_tready_reg;` in `STATE_WAIT_END`. In the parent revision that state leaves on `s_axis_tvalid && s_axis_tlast` without looking at `s_axis_tready_reg`, so when `tready_reg` is 0 the last beat has not transferred but the FSM treats the frame as ended; `STATE_PAYLOAD` in the same file already used the `!s_axis_tready_reg` idiom at `tlast`. That reading is mine, from the diff and the sibling idiom: the commit has no explanation and I did not simulate the upstream module.

### 4.5 Detection and cost

```systemverilog
a_consume_needs_valid: assert property (@(posedge clk) disable iff (rst)
    consumed |-> rand_valid_i);
```

Fires on buggy, silent on fixed (`run_all.sh`). Cost: negligible simulation and formal cost; it must be instantiated for each consume/valid pair, though that can be generated from an interface (any `*_consumed` or `*_ready` paired with its `*_valid`). The main requirement is that the interface expose a valid; a design that consumes an unqualified input has nothing to check against. False positives are rare because the implication is the protocol definition.

## 5. Bug 5: unguarded FSM escape cancels hash padding (HMAC)

### 5.1 Instance

OpenTitan `prim_sha2_pad` (used by HMAC), `hw/ip/prim/rtl/prim_sha2_pad.sv`. Issue #23936, "Don't allow skipping the padding after stopping a hash operation" (closed 2024-12-20), https://github.com/lowRISC/opentitan/issues/23936. Fix commit `78c26fbfc34bc6e0c8dcadaf5f12e034650558a6`, 2024-12-10, "Do not skip padding after a hash stop command".

The module appends the SHA-2 padding (0x80, zeros, 64- or 128-bit length) after the last message block.

### 5.2 Mechanism and minimal reproducer

After the `case` that sequences the padding states (`StPad80`, `StPad00`, `StLenHi`, `StLenLo`), the next-state logic ended with `if (!sha_en_i) st_d = StIdle; else if (hash_go) st_d = StFifoReceive;`. The trailing `else if` overrides the case for every state, including the padding states. The issue explains it: after a stop, software can start a new hash and "cause the hardware to abort the padding and restart the hashing". The fix is the one-line removal of that `else if`.

```systemverilog
// Reduced from OpenTitan prim_sha2_pad (issue 23936; fix 78c26fbfc3).
// After 'stop' the FSM must append padding (P80,P00,LHI,LLO) before the digest. 'go' restarts hashing.
module dut(input clk, rst, en, go, stop, output reg [2:0] st);
  localparam IDLE = 0, RECV = 1, P80 = 2, P00 = 3, LHI = 4, LLO = 5;
  reg [2:0] st_d;
  always @* begin
    st_d = st;
    case (st)
      IDLE: if (go)   st_d = RECV;
      RECV: if (stop) st_d = P80;
      P80:  st_d = P00;
      P00:  st_d = LHI;
      LHI:  st_d = LLO;
      LLO:  st_d = IDLE;
      default: st_d = IDLE;
    endcase
    if (!en) st_d = IDLE;
    else if (go) st_d = RECV;   // BUG: unguarded escape, also fires in the padding states
  end
  always @(posedge clk) st <= rst ? IDLE : st_d;
endmodule
```

Testbench: start, stop, then pulse `go` during padding; the FSM must still reach the last length state. Buggy: never reaches it, FAIL. Fixed: PASS.

### 5.3 Survival analysis

It was found by coverage closure, not by a failing test: four FSM transitions were uncovered, and inspecting why showed that they were reachable only by the override. The maintainers write that they "concluded that this is NOT a terrible bug for Earlgrey-PROD", because software is expected to wait for the done interrupt. So it survived because the triggering input (a start immediately after a stop) is outside the documented software protocol; directed tests follow that protocol. It is a contract the hardware did not enforce, instead of one the software violated by accident.

### 5.4 General class and second instance

**Unguarded FSM escape**: a transition that applies in every state (or in states it should not apply to) because it sits after, and overrides, the per-state logic. Invariant: a multi-state sequence has no exits other than its successor and the declared global resets.

Second instance (verified at source): OpenTitan `tlul_lc_gate`, issue #13363 (closed 2022-06-23), https://github.com/lowRISC/opentitan/issues/13363, fix `23ed65d7cc8cdf7b48bff47271a69b6527158bc9` ("[tlul] Fix state transition"). In `StError` the FSM went straight to `StActive` when the enable returned; the commit message says it "should transition to OutstandingError state to handle any transactions that were already received", and the issue shows an error response that was never sent. A transition bypassing a mandatory draining state, the same invariant as the HMAC padding sequence.

### 5.5 Detection and cost

```systemverilog
a_pad_seq: assert property (@(posedge clk) disable iff (rst)
    (st >= 2 && st <= 4) |=> st == $past(st) + 1);
```

Fires on the buggy version only. Coverage did the work here, which is itself a lesson: the uncovered-transition report was the detector, and its cost is the human triage of every uncovered transition. As an assertion the cost is small, but the property encodes the intended sequence, so it needs a specification of the sequence and does not generalise by itself. A structural lint rule that is cheaper and general: flag any assignment to the next-state variable that follows the `case` statement and is not guarded by the `case` itself (priority overrides).

## 6. Supplementary case: a silicon erratum (STM32F76x/F77x Ethernet MAC)

This is a sixth case, outside the required five, added to bring in a silicon-errata source. It is weaker on the "identifiable RTL mechanism" rule, and I say why below.

### 6.1 Instance

ST errata sheet ES0334 Rev 6 (July 2019), STM32F76xxx and STM32F77xxx device limitations, section 2.16.3, "MAC stuck in the Idle state on receiving the TxFIFO flush command exactly 1 clock cycle after a transmission completes". Read from a mirror of the sheet, https://kolegite.com/EE_library/datasheets_and_manuals/MCU/ST/STM32F767/Errata_sheet.pdf (accessed 2026-11-11); I could not fetch ST's own host from this machine. The sheet lists the erratum as applying to both silicon revisions in its summary table.

### 6.2 Mechanism and reproducer

The erratum states: a TxFIFO flush stops frame transfer and the TxFIFO read controller goes to Idle (`TFRS=00` in `ETH_MACDBGR`) and then resumes normal operation; but "if the TxFIFO read controller receives the TxFIFO flush command exactly one clock cycle after receiving the status from the MAC, the controller remains stuck in the Idle state and stops transmitting frames from the TxFIFO", recoverable only by reset. Workaround: do not use flush, or wait for the TxFIFO to be empty first.

The sheet gives the symptom and the one-cycle trigger window but not the RTL, which is not public. The reproducer is therefore a behavioural model of the documented behaviour, not a reconstruction of ST's logic: re-arming after a flush is suppressed when the flush coincides with the delayed status. The testbench sweeps the flush offset after the status from 0 to 3 cycles and checks the controller can send again; only offset 1 fails on the buggy model, as the erratum describes.

```systemverilog
// Behavioural model of STM32F76x/F77x erratum ES0334 2.16.3 (Ethernet MAC TxFIFO read controller).
// The cause inside ST's IP is not public; this model reproduces the DOCUMENTED behaviour only:
// a flush exactly one cycle after the MAC status leaves the controller stuck in Idle (TFRS=00).
module dut(input clk, rst, flush, status, start, output reg [1:0] tfrs, output reg armed);
  reg status_d;
  always @(posedge clk) begin
    status_d <= status;
    if (rst) begin tfrs <= 0; armed <= 1; status_d <= 0; end
    else if (flush) begin
      tfrs  <= 0;                  // flush drops the frame in flight and returns to Idle
      armed <= !status_d;          // BUG: re-arm is lost if the flush lands 1 cycle after status
    end
    else if (armed && start && tfrs == 0) tfrs <= 1;   // normal operation resumes: next frame starts
    else if (status) tfrs <= 0;                        // MAC status ends the frame
  end
endmodule
```

### 6.3 Survival, class and detection

It survived because the trigger is a single-cycle coincidence between a software command and an internal event, and a vendor can ship with the workaround documented (do not flush). It belongs to the class of Section 3 (control signal skewed against its FSM region): a command effective in the wrong cycle relative to a status event. The class check `flush |=> armed` (in `sva.sv`) fires on the buggy model and not on the fixed one. Its cost is the same as for bug 3: it must be written per command and state. Because the model is a guess at the mechanism, the check shows that the class property is expressible and catches a model of the documented behaviour; it does not prove anything about ST's silicon.

## 7. Synthesis: what Anvil prevents and what it does not

### 7.1 Classes and what catches them

| Class | Found by in practice | Caught by | Resists |
|---|---|---|---|
| 1 Orphaned register | Not documented | Lint on unused `_next`, naming-convention rule, unreachable cover | Designs without a naming convention; passes every functional test that avoids the corner |
| 2 Multiple drivers, degenerate parameter | Multi-driven-net report at one parameter (commit message) | Verilator `MULTIDRIVEN` at corner values | Simulation (X on an unread net) |
| 3 Strobe outliving its region | Constrained-random DV with a spec check | SVA on strobe scope | Directed tests; each signal looks right alone |
| 4 Advance without valid | Interface assertion in regression | consume implies valid (SVA) | Output-only checks (known-answer tests pass) |
| 5 Unguarded FSM escape | Coverage closure | Sequence SVA, override lint rule | Spec-following directed tests |

### 7.2 What Anvil's type system does to each class

This section reasons from Anvil's semantics as given in the project brief (affine channel endpoints, rendezvous handshakes with backpressure, static checking of event timing, and no shared-memory concurrency). I have not run the Anvil compiler for this part, so the verdicts are about the language model, and each should be confirmed by writing the corresponding Anvil process.

**Eliminated by construction.**

- **Class 2, multiple drivers.** Channel endpoints are affine and point-to-point, and there is no continuous `assign` over a shared vector, so two sources cannot drive one destination. The degenerate-parameter way to get there (two generate instances writing overlapping slices) has no counterpart.
- **Class 4, advance without valid.** A `recv` completes only when the sender's message is valid, and the consumption is the handshake itself. In Anvil the randomness would arrive on a channel, and a state that proceeds without it would not type-check or would simply block. The condition is conditional on the data crossing a channel; an entropy value read from a plain register or an input that is not a channel has no handshake, so the guarantee does not cover it.

**Reduced but not eliminated.**

- **Class 3, strobe outliving its region.** There is no free-standing strobe wire derived from state; writes are `set` operations and messages, and the tracker would be explicit state. This removes the specific mechanism (a registered strobe seen in the next state through an implicit wire). It does not stop a designer from performing the clear twice or from forgetting to reset the tracker, which are sequencing errors in explicit state. I would expect the bug to be harder to write, not impossible. The STM32 erratum (Section 6) is the same class and gets the same verdict: a command and a status message that both arrive on channels are ordered by the handshake, but a hardware FSM that mishandles a command in the cycle after a status event is a logic error in explicit state that the types do not see.
- **Class 5, unguarded FSM escape.** Anvil has no separate next-state `case` with an override at the end; control flow is structured sequencing, so the particular pattern (a trailing priority `else if`) does not exist. A process that accepts a `go` message in the middle of the padding sequence is still well typed, because whether padding may be cancelled is a protocol decision, and the type system does not know the decision. Static timing checks guarantee that the schedule is consistent, not that it is the intended one.

**Outside its reach.**

- **Class 1, orphaned register.** A register that is declared, read, and never set is a functional omission. Nothing in affine channel typing requires that a register be updated. It could plausibly be caught by a dead-register warning in the compiler, but that is a lint, not a type error, and I have not checked whether Anvil implements one.
- The **physical consequences** of class 4. The side-channel property (fresh masks per round) is physical. Anvil makes the consume-only-with-valid rule structural; it does not know whether valid randomness is actually fresh, which is a property of the entropy source.

### 7.3 Reading across the five

Anvil's strengths are on structural, communication-shaped faults (classes 2 and 4, and part of 3 and 5): the ones where hardware silently does something the connections do not authorise. Its weaknesses are on faults that are functional or intentional: a missing update (class 1), a sequencing mistake in explicit state (class 3), and a permissive protocol (class 5). Those are specification faults, and the answer is the same as for SystemVerilog: an assertion or a property that states the intent. Counting honestly: two of five eliminated for the instances studied, two reduced, one untouched, with the caveat that two of the five (3 and 5) depend on how a designer would have written the Anvil version.

The practical recommendation that follows from the five is to pair Anvil with the checks that remain useful: an unreachable-cover check for registers, and a protocol-level assertion for each multi-step sequence, because those catch what the type system cannot.

## 8. Limitations

- The reproducers for bugs 3, 4 and 5 (and the supplementary erratum) are models of the fault mechanism from the fix diff, commit message and issue text. I did not run the upstream OpenTitan testbenches or reproduce the failures on the original RTL.
- Second instances were checked against their sources (issue text and fix diffs) with two caveats: the class 4 instance (`axis_gmii_tx`) is my reading of a one-line diff with no commit message, and the class 3 instance within OpenTitan is the same IP (AES) as the main bug, which is why the STM32 erratum is also cited. The exclusion-list entries I first proposed (VHDL 16550 UART, OpenCores uart16550, Sutherland and Mills) could not be located in public repositories from this machine, so I dropped them rather than cite them unverified. Ibex #300 turned out to have a different RTL root cause from the one the exclusion list implies (a wrong default assignment), so I moved it to class 1.
- The supplementary erratum model reproduces the documented behaviour only; the mechanism inside ST's IP is not public, and I read the sheet from a third-party mirror.
- Survival analysis is inference from the mechanism, except where a quotation is given.
- Bug 2 is a structural defect that the maintainer calls spurious; I did not find a functional failure caused by it.
- The Anvil analysis was done on paper, from the language description; it was not checked against the compiler.

## Appendix: running everything

`bug_study/run_all.sh` runs the five reproducers with iverilog (buggy must fail, fixed must pass), the class-level SVA checks for bugs 3 to 5 with Verilator 5 `--assert`, and the lint checks for bugs 1 and 2. On this machine every check behaved as expected (`ALL CHECKS AS EXPECTED`). Sources are in `sources.md`; rejected candidates are in `search_log.md`.
