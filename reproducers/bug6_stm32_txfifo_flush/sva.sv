// Class check: a control command must leave the FSM able to continue, whatever the preceding event timing.
module chk(input clk, rst, flush, armed);
  a_flush_resumes: assert property (@(posedge clk) disable iff (rst) flush |=> armed)
    else $error("controller not re-armed after flush");
endmodule
bind dut chk c(.clk(clk), .rst(rst), .flush(flush), .armed(armed));
