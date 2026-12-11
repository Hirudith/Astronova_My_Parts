`timescale 1ns / 1ps
// fir8_tmr: 8-tap FIR filter with TMR (docs/SPEC.md, section 5).
// Written by: Hirudith


module fir8_tmr (
    input  logic               clk,
    input  logic               rst,        // synchronous reset, active high
    input  logic               in_valid,   // 1 = take x_in at this rising edge
    input  logic signed [15:0] x_in,       // input sample
    output logic               out_valid,  // 1 while y_out holds a new result (2-cycle delay)
    output logic signed [15:0] y_out ,     // result for that sample
    output logic [2:0]         mismatch     // one flag per lane: 1 = this lane disagrees
);

logic [16:0] word0, word1, word2;
logic [16:0] voted;      // the 2-of-3 answer



//lane0, lane1, lane2 are the three copies of the FIR filter
(* DONT_TOUCH = "yes" *)
fir8 lane0 (
    .clk      (clk),
    .rst      (rst),
    .in_valid (in_valid),
    .x_in     (x_in),
    .out_valid(word0[16]),
    .y_out    (word0[15:0])
);


//lane1 and lane2 are the other two copies of the FIR filter

(* DONT_TOUCH = "yes" *)
fir8 lane1 (
    .clk      (clk),    
    .rst      (rst),
    .in_valid (in_valid),
    .x_in     (x_in),
    .out_valid(word1[16]),
    .y_out    (word1[15:0])
);
//lane2 is the third copy of the FIR filter

(* DONT_TOUCH = "yes" *)
fir8 lane2 (
    .clk      (clk),
    .rst      (rst),
    .in_valid (in_valid),
    .x_in     (x_in),
    .out_valid(word2[16]),
    .y_out    (word2[15:0])
);

vote3 #(.W(17)) voter(
    .a(word0),
    .b(word1),
    .c(word2),
    .y(voted)
);

assign {out_valid, y_out} = voted;

assign mismatch[0] = (word0 != voted);
assign mismatch[1] = (word1 != voted);
assign mismatch[2] = (word2 != voted);

endmodule