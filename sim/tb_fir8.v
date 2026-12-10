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
//   - one cycle after a sample is taken, out_valid is 1 and y_out is correct;
//   - in every idle cycle, out_valid is 0.

module tb_fir8;

    reg                clk      = 1'b0;
    reg                rst      = 1'b1;
    reg                in_valid = 1'b0;
    reg  signed [15:0] x_in     = 16'sd0;
    wire               out_valid;
    wire signed [15:0] y_out;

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
    task tick;
        begin
            @(posedge clk);
            #1;
        end
    endtask

    integer fd, n_fields, vec_rst, vec_x, vec_y;
    integer samples = 0, errors = 0, gaps, g, seed;
    reg [8*256-1:0] path;
    reg signed [15:0] expected;

    task report_error;
        input [8*40-1:0] what;
        begin
            errors = errors + 1;
            if (errors <= 10)
                $display("  ERROR at sample %0d: %0s (x = %0d, expected y = %0d, got y = %0d, out_valid = %b)",
                         samples, what, $signed(x_in), expected, y_out, out_valid);
        end
    endtask

    initial begin
        seed = 20261209;
        if (!$value$plusargs("VECTORS=%s", path))
            path = "sim/vectors/fir_vectors.txt";
        fd = $fopen(path, "r");
        if (fd == 0) begin
            $display("Cannot open the vector file. Run: python3 model/fir_model.py");
            $finish;
        end

        while (!$feof(fd)) begin
            n_fields = $fscanf(fd, "%d %h %h\n", vec_rst, vec_x, vec_y);
            if (n_fields == 3) begin
                expected = vec_y[15:0];

                if (vec_rst == 1) begin              // reset: two cycles, no samples
                    in_valid = 1'b0;
                    rst = 1'b1;
                    tick;
                    tick;
                    rst = 1'b0;
                    if (out_valid !== 1'b0) report_error("out_valid not 0 after reset");
                end

                gaps = {$random(seed)} % 3;          // 0, 1 or 2 idle cycles
                for (g = 0; g < gaps; g = g + 1) begin
                    in_valid = 1'b0;
                    tick;
                    if (out_valid !== 1'b0) report_error("out_valid not 0 in an idle cycle");
                end

                x_in = vec_x[15:0];                  // present the sample...
                in_valid = 1'b1;
                tick;                                // ...it is taken at this edge
                if (out_valid !== 1'b1)  report_error("out_valid not 1 after a sample");
                if (y_out !== expected)  report_error("wrong y_out");
                samples = samples + 1;
            end
        end
        $fclose(fd);

        in_valid = 1'b0;
        tick;
        if (out_valid !== 1'b0) report_error("out_valid not 0 after the last sample");

        if (samples == 0)
            $display("T1 FAIL: no vectors were read from %0s", path);
        else if (errors == 0)
            $display("T1 PASS: all %0d outputs match the Python model.", samples);
        else
            $display("T1 FAIL: %0d errors in %0d samples (first 10 shown above).", errors, samples);
        $finish;
    end

    initial begin                                    // safety net if something hangs
        #10_000_000;
        $display("T1 FAIL: timeout");
        $finish;
    end

endmodule
