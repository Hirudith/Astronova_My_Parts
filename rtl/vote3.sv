`timescale 1ns / 1ps
// vote3: bit-by-bit majority voter (docs/SPEC.md, section 4).
// Written by: Hirudith
//
// For every bit position, y is 1 when at least two of a, b and c are 1.
// No clock: y follows the inputs straight away.
//
// The port list below is fixed by the spec, so that the testbench and the TMR
// wrapper fit around this module. Everything inside it is yours.

module vote3 #(
    parameter int W = 1                // number of bits
) (
    input  logic [W-1:0] a,
    input  logic [W-1:0] b,
    input  logic [W-1:0] c,
    output logic [W-1:0] y
);

    // TODO (Hirudith): write the voter here, following SPEC.md section 4.
   assign y = (a & b) | (a & c) | (b & c) ;


    // Run "bash sim/run_vote3.sh" from the repository root to test it (test T2)
endmodule
