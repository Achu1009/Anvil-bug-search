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
