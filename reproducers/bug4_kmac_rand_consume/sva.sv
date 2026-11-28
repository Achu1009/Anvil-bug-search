// Class check: a consume/advance that depends on an input requires that input to be valid.
module chk(input clk, rst, consumed, rand_valid_i);
  a_consume_needs_valid: assert property (@(posedge clk) disable iff (rst)
      consumed |-> rand_valid_i)
    else $error("randomness consumed while not valid");
endmodule
bind dut chk c(.clk(clk), .rst(rst), .consumed(consumed), .rand_valid_i(rand_valid_i));
