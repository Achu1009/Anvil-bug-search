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
