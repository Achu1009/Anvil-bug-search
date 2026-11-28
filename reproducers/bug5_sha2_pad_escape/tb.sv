module tb;
  reg clk = 0, rst = 1, en = 1, go = 0, stop = 0; wire [2:0] st; integer errs = 0, i, seen_llo = 0;
  dut d(clk, rst, en, go, stop, st);
  always #5 clk = ~clk;
  always @(posedge clk) if (st == 5) seen_llo = 1;
  initial begin
    repeat (2) @(posedge clk); #1 rst = 0; go = 1; @(posedge clk); #1 go = 0;   // start hashing
    @(posedge clk); #1 stop = 1; @(posedge clk); #1 stop = 0;                    // stop: padding begins
    go = 1; @(posedge clk); #1 go = 0;     // software restarts while padding is in flight
    repeat (10) @(posedge clk); #1;
    if (!seen_llo) begin errs = errs + 1; $display("padding aborted: never reached the length-low state"); end
    if (errs) $display("RESULT: FAIL (padding cancelled)"); else $display("RESULT: PASS"); $finish;
  end
endmodule
