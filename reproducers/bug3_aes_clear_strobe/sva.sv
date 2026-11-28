// Class check: an internally generated strobe must not outlive the FSM region that generated it.
module chk(input clk, rst, input [1:0] st, input we_q);
  a_strobe_scope: assert property (@(posedge clk) disable iff (rst)
      ($past(st) != 0 && st == 0) |-> !we_q)
    else $error("stale internal strobe visible after returning to IDLE");
endmodule
bind dut chk c(.clk(clk), .rst(rst), .st(st), .we_q(we_q));
