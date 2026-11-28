// Behavioural model of STM32F76x/F77x erratum ES0334 2.16.3 (Ethernet MAC TxFIFO read controller).
// The cause inside ST's IP is not public; this model reproduces the DOCUMENTED behaviour only:
// a flush exactly one cycle after the MAC status leaves the controller stuck in Idle (TFRS=00).
module dut(input clk, rst, flush, status, start, output reg [1:0] tfrs, output reg armed);
  reg status_d;
  always @(posedge clk) begin
    status_d <= status;
    if (rst) begin tfrs <= 0; armed <= 1; status_d <= 0; end
    else if (flush) begin
      tfrs  <= 0;                  // flush drops the frame in flight and returns to Idle
      armed <= !status_d;          // BUG: re-arm is lost if the flush lands 1 cycle after status
    end
    else if (armed && start && tfrs == 0) tfrs <= 1;   // normal operation resumes: next frame starts
    else if (status) tfrs <= 0;                        // MAC status ends the frame
  end
endmodule
