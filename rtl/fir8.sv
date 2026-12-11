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
    input  logic               clk,
    input  logic               rst,        // synchronous reset, active high
    input  logic               in_valid,   // 1 = take x_in at this rising edge
    input  logic signed [15:0] x_in,       // input sample
    output logic               out_valid,  // 1 in the cycle after a sample is taken
    output logic signed [15:0] y_out       // result for that sample
);

    //the constants are the weights of the fir8 filter, 
    localparam logic signed[15:0] H0 = 16'sd512;
    localparam logic signed[15:0] H1 = 16'sd2048;
    localparam logic signed[15:0] H2 = 16'sd5120;
    localparam logic signed[15:0] H3 = 16'sd8704;
    localparam logic signed[15:0] H4 = 16'sd8704;
    localparam logic signed[15:0] H5 = 16'sd5120;
    localparam logic signed[15:0] H6 = 16'sd2048;
    localparam logic signed[15:0] H7 = 16'sd512;  

    logic signed [15:0] x1,x2,x3,x4,x5,x6,x7;
    logic signed [30:0] sum; // 31-bit signed signal to hold the sum of the products

    always_comb begin
        sum = H0*x_in + H1*x1 + H2*x2 + H3*x3 + H4*x4 + H5*x5 + H6*x6 + H7*x7;
    end
     always_ff @(posedge clk) begin
        if (rst) begin
            // Reset: clear the stored samples and say "no result".
            x1 <= '0;  x2 <= '0;  x3 <= '0;  x4 <= '0;
            x5 <= '0;  x6 <= '0;  x7 <= '0;
            out_valid <= 1'b0;
        end else if (in_valid) begin
            // A new sample: store the result (computed from the OLD queue) ...
            y_out <= sum[30:15];  // divide by 2^15, rounding down
            out_valid <= 1'b1;
            // ... and move the queue along by one place.
            x1 <= x_in;
            x2 <= x1;
            x3 <= x2;
            x4 <= x3;
            x5 <= x4;
            x6 <= x5;
            x7 <= x6;
        end else begin
            // Idle cycle: nothing is stored, no result.
            out_valid <= 1'b0;
        end
    end

endmodule
