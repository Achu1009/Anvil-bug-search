// Class check: a multi-state sequence (P80 -> P00 -> LHI -> LLO) has no exits except its successor.
module chk(input clk, rst, input [2:0] st);
  a_pad_seq: assert property (@(posedge clk) disable iff (rst)
      (st >= 2 && st <= 4) |=> st == $past(st) + 1)
    else $error("padding sequence left early");
endmodule
bind dut chk c(.clk(clk), .rst(rst), .st(st));
