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
    // FIX (c6ecd770e7): only drive the field when it exists
    if (S_ID_WIDTH > 0) begin
      assign int_cmd_tid[m*S_ID_WIDTH +: S_ID_WIDTH_INT] = cmd_tid_reg;
    end
  end endgenerate
  assign tid_bit0 = int_cmd_tid[0];
endmodule
