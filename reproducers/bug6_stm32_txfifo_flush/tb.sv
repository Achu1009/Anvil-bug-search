module tb;
  reg clk = 0, rst = 1, flush = 0, status = 0, start = 0; wire [1:0] tfrs; wire armed; integer errs = 0, k, j;
  dut d(clk, rst, flush, status, start, tfrs, armed);
  always #5 clk = ~clk;
  task cyc; begin @(posedge clk); #1; end endtask
  // flush 'off' cycles after the MAC status; the controller must then be able to send a new frame
  task trial(input integer off);
    begin
      rst = 1; cyc; cyc; rst = 0; cyc;
      start = 1; cyc; start = 0; cyc;                 // a frame is in flight (tfrs = 1)
      status = 1; if (off == 0) flush = 1; cyc; status = 0; flush = 0;
      for (j = 1; j <= off; j = j + 1) begin if (j == off) flush = 1; cyc; flush = 0; end
      repeat (3) cyc;
      start = 1; cyc; start = 0; cyc;                 // try to transmit again
      if (tfrs !== 1) begin errs = errs + 1; $display("flush %0d cycle(s) after status: controller stuck in Idle", off); end
    end
  endtask
  initial begin
    for (k = 0; k < 4; k = k + 1) trial(k);
    if (errs) $display("RESULT: FAIL (stuck in Idle)"); else $display("RESULT: PASS"); $finish;
  end
endmodule
