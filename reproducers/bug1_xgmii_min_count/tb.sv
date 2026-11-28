module tb;
  reg clk = 0, rst = 1, v = 0, l = 0; wire done; wire [7:0] len; integer errs = 0;
  dut #(.MIN_LEN(4)) d(clk, rst, v, l, done, len);
  always #5 clk = ~clk;
  task frame(input integer n, input integer expect_len);
    integer i;
    begin
      for (i = 0; i < n; i = i + 1) begin v = 1; l = (i == n-1); @(posedge clk); #1; end
      v = 0; l = 0;
      repeat (12) @(posedge clk);   // wait out padding and the idle reload cycle
      if (len !== expect_len) begin errs = errs + 1;
        $display("frame of %0d beats: on-wire length %0d, expected %0d", n, len, expect_len); end
    end
  endtask
  initial begin
    repeat (3) @(posedge clk); rst = 0; @(posedge clk); #1;
    frame(1, 4);   // short frame must be padded to MIN_LEN
    frame(6, 6);   // long frame unchanged
    if (errs) $display("RESULT: FAIL (runt frame emitted)"); else $display("RESULT: PASS"); $finish;
  end
endmodule
