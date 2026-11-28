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
      C2: if (rand_valid_i) begin  // FIX (e567bb31ec): only move on with fresh randomness
        consumed = 1; st_d = C3;
      end
      C3:   st_d = IDLE;
    endcase
  end
  always @(posedge clk) st <= rst ? IDLE : st_d;
endmodule
