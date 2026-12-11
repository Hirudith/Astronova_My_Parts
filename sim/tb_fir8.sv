`timescale 1ns / 1ps
// tb_fir8: test T1 in docs/SPEC.md.
// Drafted with Claude; checked and owned by Hirudith.
//
// Reads the vectors written by model/fir_model.py, feeds every sample to fir8,
// and compares every output with the Python model's answer. Between samples it
// inserts 0 to 2 idle cycles (in_valid = 0), chosen with a fixed seed, to check
// that the filter only moves when a sample arrives.
//
// What is checked, from the interface in SPEC.md section 3:
//   - after a reset, out_valid is 0;
//   - LATENCY edges after a sample is taken (counting the edge that takes it),
//     out_valid is 1 and y_out is correct;
//   - after every other edge, out_valid is 0.
// Every edge is checked against what the model says should be due at that edge,
// so a result that comes one edge early or late is an error too.

module tb_fir8;

    // Edges from a sample being taken to its result (SPEC.md section 3, decision F6).
    localparam int LATENCY = 2;

    logic               clk      = 1'b0;
    logic               rst      = 1'b1;
    logic               in_valid = 1'b0;
    logic signed [15:0] x_in     = '0;
    logic               out_valid;
    logic signed [15:0] y_out;

    fir8 dut (
        .clk      (clk),
        .rst      (rst),
        .in_valid (in_valid),
        .x_in     (x_in),
        .out_valid(out_valid),
        .y_out    (y_out)
    );

    always #5 clk = ~clk;   // 10 ns clock period; the value does not matter in simulation

    // Wait for the next rising edge, then 1 ns more so the outputs have settled.
    // Inputs are changed at that moment too, well away from the next edge.
    task automatic tick;
        @(posedge clk);
        #1;
    endtask

    int fd, n_fields, vec_rst, vec_x, vec_y;
    int samples = 0, outputs = 0, errors = 0, gaps, seed = 20261209;
    string path;

    // What should come out, edge by edge: entry 0 is for the newest edge,
    // entry LATENCY-1 is the one that is due now.
    logic               due_valid [0:LATENCY-1];
    logic signed [15:0] due_y     [0:LATENCY-1];

    task automatic report_error(input string what);
        errors++;
        if (errors <= 10)
            $display("  ERROR after sample %0d: %s (expected y = %0d, got y = %0d, out_valid = %b)",
                     samples, what, due_y[LATENCY-1], y_out, out_valid);
    endtask

    // One clock edge with the inputs already set: record what this edge should
    // produce LATENCY edges from now, then check what is due now.
    task automatic step(input logic taken, input logic signed [15:0] y_expected);
        tick;
        for (int i = LATENCY-1; i > 0; i--) begin
            due_valid[i] = due_valid[i-1];
            due_y[i]     = due_y[i-1];
        end
        due_valid[0] = taken;
        due_y[0]     = y_expected;

        if (out_valid !== due_valid[LATENCY-1])
            report_error(due_valid[LATENCY-1] ? "out_valid not 1 when a result is due"
                                              : "out_valid not 0 when no result is due");
        else if (due_valid[LATENCY-1]) begin
            outputs++;
            if (y_out !== due_y[LATENCY-1]) report_error("wrong y_out");
        end
    endtask

    // A reset empties the pipeline, so nothing is due after it.
    task automatic clear_due;
        for (int i = 0; i < LATENCY; i++) begin
            due_valid[i] = 1'b0;
            due_y[i]     = '0;
        end
    endtask

    initial begin
        clear_due();
        if (!$value$plusargs("VECTORS=%s", path))
            path = "sim/vectors/fir_vectors.txt";
        fd = $fopen(path, "r");
        if (fd == 0) begin
            $display("Cannot open %s. Run: python3 model/fir_model.py", path);
            $finish;
        end

        while (!$feof(fd)) begin
            n_fields = $fscanf(fd, "%d %h %h\n", vec_rst, vec_x, vec_y);
            if (n_fields == 3) begin

                if (vec_rst == 1) begin              // reset: two cycles, no samples
                    in_valid = 1'b0;
                    // First let any result still in the pipeline come out and be
                    // checked; a reset would throw it away.
                    for (int i = 1; i < LATENCY; i++) step(1'b0, '0);
                    rst = 1'b1;
                    tick;
                    tick;
                    rst = 1'b0;
                    clear_due();
                    if (out_valid !== 1'b0) report_error("out_valid not 0 after reset");
                end

                gaps = {$random(seed)} % 3;          // 0, 1 or 2 idle cycles
                for (int g = 0; g < gaps; g++) begin
                    in_valid = 1'b0;
                    step(1'b0, '0);
                end

                x_in = vec_x[15:0];                  // present the sample...
                in_valid = 1'b1;
                step(1'b1, vec_y[15:0]);             // ...it is taken at this edge
                samples++;
            end
        end
        $fclose(fd);

        in_valid = 1'b0;                             // let the last results come out
        for (int i = 0; i < LATENCY; i++) step(1'b0, '0);

        if (samples == 0)
            $display("T1 FAIL: no vectors were read from %s", path);
        else if (errors == 0 && outputs == samples)
            $display("T1 PASS: all %0d outputs match the Python model (delay %0d cycles).",
                     outputs, LATENCY);
        else
            $display("T1 FAIL: %0d errors; %0d of %0d results checked (first 10 errors shown above).",
                     errors, outputs, samples);
        $finish;
    end

    initial begin                                    // safety net if something hangs
        #10ms;
        $display("T1 FAIL: timeout");
        $finish;
    end

endmodule
