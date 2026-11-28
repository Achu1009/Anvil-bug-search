# Search log (accessed 2026-11-11)

## Method
GitHub REST search (issues, commits, labels) via `gh api`, then diff inspection of fix commits. A candidate is kept only if
a fix commit or maintainer-confirmed RTL change exposes the mechanism. Every kept bug was checked against Section 5 of the brief.

## Searched
- alexforencich/verilog-ethernet: closed issues (30 listed), full commit log 2023-06 to 2025-02 (fix commits read by diff).
- alexforencich/verilog-pcie, verilog-uart: closed issues listed; nothing usable (usage questions, port requests).
- enjoy-digital/litex: keyword search (deadlock/glitch/overflow); results were firmware/BIOS/CPU issues and LiteX is partly blacklisted. Dropped.
- lowRISC/opentitan: labels IP:hmac, IP:kmac, IP:aes, IP:usbdev, IP:spi_host with Type:Bug, closed. Fix commits read by diff.

## Kept (see sources.md)
- verilog-ethernet f400372b1c (axis_xgmii_tx_32, orphaned register)
- verilog-ethernet c6ecd770e7 (axis_ram_switch, multi-driver at S_ID_WIDTH=0)
- OpenTitan #11431 / aa5a0d91a1 (AES, strobe held two cycles)
- OpenTitan #12996 / e567bb31ec (KMAC, advance and consume without valid randomness)
- OpenTitan #23936 / 78c26fbfc3 (HMAC prim_sha2_pad, unguarded FSM transition cancels padding)

## Rejected
- verilog-ethernet #97: user used the wrong RX clock; no RTL defect.
- verilog-ethernet #61: user left tready unconnected; wiring error.
- verilog-ethernet #199: reporter retracted ("misread code").
- verilog-ethernet #186 (udp_checksum_gen_64 registered `full` lag): plausible in source (s_udp_hdr_ready is registered from header_fifo_ready) but
  no fix commit and no maintainer confirmation; reserve as second-instance material only.
- verilog-ethernet e493c6cdb4 (axis_fifo frame pause): clear diff but AXI-Stream component, and class overlaps the KMAC handshake bug. Kept in reserve.
- verilog-ethernet b784f23c71 (axis_gmii_tx WAIT_END tready): could not isolate the failure mechanism from the diff alone.
- OpenTitan #17644 (spi_host TXEMPTY off by one): fixed by documentation only; no RTL change.
- OpenTitan #10678 (usbdev missing SOF): missing feature, not a defect in existing logic.
- OpenTitan #23181 / #23014 (HMAC digest-size switching): fix is spread over a PR, mechanism not yet isolated. Reserve.

## Second-instance verification and errata search (2026-11-11, second pass)
- Ibex #300: read issue and fix 3c01f7d9e3. Root cause is `nmi_mode_d = 1'b0` default (register continuously cleared), not the NMI level-sensitivity the exclusion list implies. Used as class 1 instance, not class 5.
- OpenTitan #2527 (usbuart): kept as class 2 instance (VCS ICSD error, fix 2a2dfe6d15; earlier attempt 5c323ef52e added another conflict).
- OpenTitan #13363 (tlul_lc_gate, fix 23ed65d7cc): kept as class 5 instance. #21940 (same module) rejected: closed by its author as an incorrect diagnosis.
- OpenTitan #10518 (AES idle off by one): kept as class 3 instance (same IP as bug 3, so also cite the erratum).
- verilog-ethernet b784f23c71: class 4 instance, reading inferred from diff and the sibling `!s_axis_tready_reg` idiom in STATE_PAYLOAD.
- Not located, dropped as unverifiable: "VHDL 16550 UART #8/#13/#14" (repo not found via GitHub search; GHswitt/uart16750 has no such issues), OpenCores uart16550 tf_push, Sutherland and Mills SNUG 2007. These were from the professor's exclusion list; not cited.
- OpenTitan #23526 (EDN valid/ready on ack error): valid handshake-protocol bug with fix commits, kept in reserve (violates valid persistence, a different sub-class).
- Errata search: RP2040 searches returned only secondary sources (code comments, issue threads); official text not retrievable. STM32 ES0334 2.16.3 read from a mirror via pdftotext and kept as supplementary case S1. Other leads not pursued: NXP MPC5606S ERR009682 (SPI RX FIFO after overflow), TI MSPM0H3216 I2C_ERR_08.
