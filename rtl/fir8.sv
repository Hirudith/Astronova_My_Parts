`timescale 1ns / 1ps
// fir8: 8-tap FIR filter (docs/SPEC.md, section 3).
// Written by: Hirudith
//
//   y[n] = floor( sum_{k=0..7} h[k] * x[n-k] / 2^15 )
//   h    = 512, 2048, 5120, 8704, 8704, 5120, 2048, 512   (Q15, same as the team's filter)
//
// The port list below is fixed by the spec, so that the testbench and, later,
// the TMR wrapper fit around this module. Everything inside it is yours.

module fir8 (
    input  wire               clk,
    input  wire               rst,        // synchronous reset, active high
    input  wire               in_valid,   // 1 = take x_in at this rising edge
    input  wire signed [15:0] x_in,       // input sample
    output reg                out_valid,  // 1 in the cycle after a sample is taken
    output reg  signed [15:0] y_out       // result for that sample
);

    // TODO (Hirudith): write the filter here, following SPEC.md section 3.
    // Run "bash sim/run_fir8.sh" from the repository root to test it (test T1).

endmodule
