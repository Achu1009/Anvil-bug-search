module tb;
  reg clk = 0, rst = 1, go = 0, rv = 0; wire consumed; wire [1:0] st; integer errs = 0, i;
  dut d(clk, rst, go, rv, consumed, st);
  always #5 clk = ~clk;
  // invariant: randomness is consumed (and the round advances) only when it is valid
  always @(posedge clk) if (!rst && consumed && !rv) begin errs = errs + 1; $display("t=%0t consumed=1 while rand_valid=0", $time); end
  initial begin
    repeat (2) @(posedge clk); #1 rst = 0; go = 1; @(posedge clk); #1 go = 0;
    for (i = 0; i < 6; i = i + 1) begin @(posedge clk); #1; end   // entropy is late: stays invalid
    rv = 1; repeat (4) @(posedge clk); #1;
    if (errs) $display("RESULT: FAIL (stale randomness consumed)"); else $display("RESULT: PASS"); $finish;
  end
endmodule
