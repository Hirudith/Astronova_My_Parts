`timescale 1ns / 1ps
// fir8: 8-tap FIR filter (docs/SPEC.md, section 3), in two pipeline stages
// (decision F6, option B).
// Written by: Hirudith. Two-stage version written with Claude at Hirudith's
// request, 11 Dec 2026.
//
//   y[n] = floor( sum_{k=0..7} h[k] * x[n-k] / 2^15 )
//   h    = 512, 2048, 5120, 8704, 8704, 5120, 2048, 512   (Q15, same as the team's filter)
//
//   Stage 1, at the edge where a sample is taken: two half-sums are stored.
//   Stage 2, at the next edge: the half-sums are added and y_out holds the result.
//
// The port list below is fixed by the spec, so that the testbench and, later,
// the TMR wrapper fit around this module.

module fir8 (
    input  logic               clk,
    input  logic               rst,        // synchronous reset, active high
    input  logic               in_valid,   // 1 = take x_in at this rising edge
    input  logic signed [15:0] x_in,       // input sample
    output logic               out_valid,  // 1 while y_out holds a new result (2-cycle delay)
    output logic signed [15:0] y_out       // result for that sample
);

    // Weights h[0] to h[7], Q15 (32768 = 1.0). Eight separate constants,
    // because Icarus does not accept a '{...} list.
    localparam logic signed [15:0] H0 = 16'sd512;
    localparam logic signed [15:0] H1 = 16'sd2048;
    localparam logic signed [15:0] H2 = 16'sd5120;
    localparam logic signed [15:0] H3 = 16'sd8704;
    localparam logic signed [15:0] H4 = 16'sd8704;
    localparam logic signed [15:0] H5 = 16'sd5120;
    localparam logic signed [15:0] H6 = 16'sd2048;
    localparam logic signed [15:0] H7 = 16'sd512;

    // The queue: the 7 previous samples. x1 = x[n-1], x2 = x[n-2], ... x7 = x[n-7].
    logic signed [15:0] x1, x2, x3, x4, x5, x6, x7;

    // ---- Stage 1: two half-sums, worked out side by side ----------------------
    // Each half's weights add up to 16384 (2^14), so a half-sum needs 30 bits
    // (same method as exercise E1).
    logic signed [29:0] half_a;    // the newest four: x[n], x[n-1], x[n-2], x[n-3]
    logic signed [29:0] half_b;    // the oldest four: x[n-4] ... x[n-7]

    always_comb begin
        half_a = H0*x_in + H1*x1 + H2*x2 + H3*x3;
        half_b = H4*x4   + H5*x5 + H6*x6 + H7*x7;
    end

    // The pipeline row: flip-flops between stage 1 and stage 2.
    logic signed [29:0] half_a_q, half_b_q;   // the stored half-sums
    logic               valid_1;              // 1 = the stored half-sums belong to a real sample

    // ---- Stage 2: add the two stored halves -------------------------------------
    logic signed [30:0] sum;       // 31 bits, as in the one-stage filter (E1)

    always_comb begin
        sum = half_a_q + half_b_q;
    end

    // ---- All the flip-flops -------------------------------------------------------
    always_ff @(posedge clk) begin
        if (rst) begin
            // Reset: clear the stored samples and the result, and empty the pipeline.
            x1 <= '0;  x2 <= '0;  x3 <= '0;  x4 <= '0;
            x5 <= '0;  x6 <= '0;  x7 <= '0;
            valid_1   <= 1'b0;
            out_valid <= 1'b0;
            y_out     <= '0;             // F7: every lane shows 0 until its first result
        end else begin
            // Stage 1: only when a new sample arrives.
            if (in_valid) begin
                half_a_q <= half_a;          // from x_in and the OLD queue
                half_b_q <= half_b;
                x1 <= x_in;                  // ... and move the queue along
                x2 <= x1;
                x3 <= x2;
                x4 <= x3;
                x5 <= x4;
                x6 <= x5;
                x7 <= x6;
            end
            valid_1 <= in_valid;

            // Stage 2: finish the sample that stage 1 stored at the previous edge.
            if (valid_1)
                y_out <= sum[30:15];         // divide by 2^15, rounding down (F5)
            out_valid <= valid_1;
        end
    end

endmodule
