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
