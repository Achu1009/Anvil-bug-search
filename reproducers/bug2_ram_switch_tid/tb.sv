// With S_ID_WIDTH=0 the TID field is unused, so nothing may drive it. Two instances driving
// opposite values (1 and 0) onto the same bit resolves to X in simulation: a contention.
module tb;
  reg [1:0] t = 2'b01; wire o; integer errs = 0;
  dut #(.S_COUNT(2), .S_ID_WIDTH(0)) d(t, o);
  initial begin
    #1;
    if (o === 1'bx) begin errs = errs + 1; $display("int_cmd_tid[0] is X: multiply driven"); end
    if (errs) $display("RESULT: FAIL (multi-driver contention)"); else $display("RESULT: PASS"); $finish;
  end
endmodule
