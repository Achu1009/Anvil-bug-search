module tb;
  reg clk = 0, rst = 1, clear = 0, wr = 0; wire started; integer errs = 0;
  dut d(clk, rst, clear, wr, started);
  always #5 clk = ~clk;
  initial begin
    repeat (3) @(posedge clk); #1 rst = 0;
    @(posedge clk); #1 clear = 1; @(posedge clk); #1 clear = 0;   // clear data-in, no real data written
    repeat (8) @(posedge clk); #1;
    if (started) begin errs = errs + 1; $display("unit started after clear with no data written"); end
    // sanity: a genuine software write must still start the unit
    rst = 1; @(posedge clk); #1 rst = 0; @(posedge clk); #1 wr = 1; @(posedge clk); #1 wr = 0;
    repeat (4) @(posedge clk); #1;
    if (!started) begin errs = errs + 1; $display("genuine write failed to start"); end
    if (errs) $display("RESULT: FAIL (spurious start)"); else $display("RESULT: PASS"); $finish;
  end
endmodule
