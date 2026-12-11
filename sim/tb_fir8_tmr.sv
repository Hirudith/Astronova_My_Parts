`timescale 1ns / 1ps
// tb_fir8_tmr: tests T3, T4 and T5 in docs/SPEC.md.
// Drafted with Claude; checked and owned by Hirudith.
//
// T3  No fault: every output matches the Python model, and mismatch stays 0.
// T4  One flipped bit in one lane, for every stored bit of every lane, one at a time.
//     Passes when no output is ever wrong, and mismatch names the faulty lane in
//     exactly the cycles where that lane's output differs from the other two.
// T5  The same bit flipped in lanes 0 and 1 at once. Passes when wrong outputs
//     appear: two faulty copies outvote the good one, which is the limit of TMR.
//
// How a bit is flipped (SPEC.md section 6): the testbench reads the register,
// forces it to the same value with one bit inverted, and releases it at once.
// The register keeps the wrong value until the circuit next writes it, which is
// what an upset does. Nothing is added to the circuit.
//
// The stored bits are found by name, so this file must match the design:
//   lanes  lane0, lane1, lane2                      (SPEC.md section 5)
//   in each lane: x1 ... x7 (16 bits), y_out (16 bits), out_valid (1 bit)  (fir8.sv)
// If a register is renamed in fir8.sv, rename it in FLIP_IN below as well.
//
// Each fault trial: reset, then the 24 samples of sim/vectors/fir_trial.txt, each
// followed by one idle cycle. The bit is flipped just after sample 12 is taken,
// which leaves 11 more samples for a flipped stored sample to pass through.

module tb_fir8_tmr;

    logic               clk      = 1'b0;
    logic               rst      = 1'b1;
    logic               in_valid = 1'b0;
    logic signed [15:0] x_in     = '0;
    logic               out_valid;
    logic signed [15:0] y_out;
    logic [2:0]         mismatch;

    fir8_tmr dut (
        .clk      (clk),
        .rst      (rst),
        .in_valid (in_valid),
        .x_in     (x_in),
        .out_valid(out_valid),
        .y_out    (y_out),
        .mismatch (mismatch)
    );

    always #5 clk = ~clk;

    task automatic tick;
        @(posedge clk);
        #1;
    endtask

    // Each lane's 17-bit output word, read by name from inside the design
    wire [16:0] word0 = {dut.lane0.out_valid, dut.lane0.y_out};
    wire [16:0] word1 = {dut.lane1.out_valid, dut.lane1.y_out};
    wire [16:0] word2 = {dut.lane2.out_valid, dut.lane2.y_out};

    // ---------------------------------------------------------------- flipping a bit
    localparam int N_REGS = 9;               // x1..x7, y_out, out_valid
    string reg_name [N_REGS];
    int    reg_bits [N_REGS];
    initial begin                             // filled one by one: Icarus refuses '{...} lists
        reg_name[0] = "x1";    reg_name[1] = "x2";    reg_name[2] = "x3";
        reg_name[3] = "x4";    reg_name[4] = "x5";    reg_name[5] = "x6";
        reg_name[6] = "x7";    reg_name[7] = "y_out"; reg_name[8] = "out_valid";
        for (int r = 0; r < N_REGS; r++) reg_bits[r] = (r == 8) ? 1 : 16;
    end

    logic [15:0] tmp16;
    logic        tmp1;

    `define FLIP16(R) begin tmp16 = R ^ (16'd1 << b); force R = tmp16; release R; end
    `define FLIP_IN(L) \
        case (r) \
            0: `FLIP16(dut.L.x1) \
            1: `FLIP16(dut.L.x2) \
            2: `FLIP16(dut.L.x3) \
            3: `FLIP16(dut.L.x4) \
            4: `FLIP16(dut.L.x5) \
            5: `FLIP16(dut.L.x6) \
            6: `FLIP16(dut.L.x7) \
            7: `FLIP16(dut.L.y_out) \
            8: begin tmp1 = ~dut.L.out_valid; force dut.L.out_valid = tmp1; release dut.L.out_valid; end \
        endcase

    task automatic flip(input int lane, input int r, input int b);
        case (lane)
            0: `FLIP_IN(lane0)
            1: `FLIP_IN(lane1)
            2: `FLIP_IN(lane2)
        endcase
    endtask

    // ---------------------------------------------------------------- test data
    localparam int MAX_VECTORS = 4096;
    localparam int TRIAL_N     = 24;
    localparam int INJECT_AT   = 12;

    int vec_rst [MAX_VECTORS];
    logic signed [15:0] vec_x [MAX_VECTORS], vec_y [MAX_VECTORS];
    int n_vec = 0;
    logic signed [15:0] trial_x [TRIAL_N], trial_y [TRIAL_N];

    task automatic load(input string path, input bit is_trial);
        int fd, r, x, y, n;
        fd = $fopen(path, "r");
        if (fd == 0) begin
            $display("Cannot open %s. Run: python3 model/fir_model.py", path);
            $finish;
        end
        n = 0;
        while (!$feof(fd)) begin
            if ($fscanf(fd, "%d %h %h\n", r, x, y) == 3) begin
                if (is_trial) begin
                    if (n < TRIAL_N) begin trial_x[n] = x[15:0]; trial_y[n] = y[15:0]; end
                end else if (n < MAX_VECTORS) begin
                    vec_rst[n] = r; vec_x[n] = x[15:0]; vec_y[n] = y[15:0];
                end
                n++;
            end
        end
        $fclose(fd);
        if (is_trial && n != TRIAL_N) begin
            $display("Expected %0d trial samples in %s, found %0d", TRIAL_N, path, n);
            $finish;
        end
        if (!is_trial) n_vec = n;
    endtask

    function automatic logic [16:0] lane_word(input int lane);
        return (lane == 0) ? word0 : (lane == 1) ? word1 : word2;
    endfunction

    // ---------------------------------------------------------------- one fault trial
    // mode 0: no fault; 1: flip (r, b) in one lane; 2: flip (r, b) in lanes 0 and 1
    int trial_wrong, trial_seen, trial_flag_err, trial_blamed_good;

    task automatic check_cycle(input int mode, input int lane, input bit want_valid,
                               input logic signed [15:0] want_y);
        logic [2:0] want_flags;
        if (out_valid !== want_valid) trial_wrong++;
        else if (want_valid && y_out !== want_y) trial_wrong++;

        want_flags = 3'b000;
        if (mode == 1) begin
            // the two healthy lanes agree, so compare the faulty lane with one of them
            if (lane_word(lane) !== lane_word(lane == 0 ? 1 : 0)) begin
                want_flags[lane] = 1'b1;
                trial_seen++;
            end
        end else if (mode == 2) begin
            // lanes 0 and 1 carry the same fault and outvote lane 2
            if (word2 !== word0) begin
                want_flags[2] = 1'b1;
                trial_blamed_good++;
            end
        end
        if (mismatch !== want_flags) trial_flag_err++;
    endtask

    task automatic run_trial(input int mode, input int lane, input int r, input int b);
        trial_wrong = 0; trial_seen = 0; trial_flag_err = 0; trial_blamed_good = 0;
        in_valid = 1'b0;
        rst = 1'b1;
        tick;
        tick;
        rst = 1'b0;
        for (int n = 0; n < TRIAL_N; n++) begin
            x_in = trial_x[n];
            in_valid = 1'b1;
            tick;                                    // sample n is taken here
            if (n == INJECT_AT) begin
                if (mode == 1) flip(lane, r, b);
                if (mode == 2) begin flip(0, r, b); flip(1, r, b); end
                #1;
            end
            check_cycle(mode, lane, 1'b1, trial_y[n]);
            in_valid = 1'b0;
            tick;                                    // idle cycle
            check_cycle(mode, lane, 1'b0, '0);
        end
    endtask

    // ---------------------------------------------------------------- the three tests
    string vec_path, trial_path;
    int t3_errors, t3_flag_errors, t3_unknown_after_reset, t3_resets, gaps, seed, since_reset;
    bit unknown_now = 1'b0;
    int t4_trials, t4_wrong, t4_flag_err, t4_visible;
    int t4_visible_by_reg [N_REGS], t4_trials_by_reg [N_REGS];
    int t5_trials, t5_wrong_trials, t5_wrong, t5_flag_err, t5_blamed;

    initial begin
        if (!$value$plusargs("VECTORS=%s", vec_path))  vec_path   = "sim/vectors/fir_vectors.txt";
        if (!$value$plusargs("TRIAL=%s", trial_path))  trial_path = "sim/vectors/fir_trial.txt";
        load(vec_path, 1'b0);
        load(trial_path, 1'b1);

        // ---- T3: no fault, the full vector set with 0 to 2 idle cycles between samples
        seed = 20261211;
        t3_errors = 0; t3_flag_errors = 0; t3_unknown_after_reset = 0; t3_resets = 0; since_reset = 0;
        for (int n = 0; n < n_vec; n++) begin
            if (vec_rst[n] == 1) begin
                in_valid = 1'b0;
                rst = 1'b1;
                tick;
                tick;
                rst = 1'b0;
                t3_resets++;
                since_reset = 0;
                if (mismatch !== 3'b000) unknown_now = 1'b1;     // see decision F7
                if (out_valid !== 1'b0) t3_errors++;
            end
            gaps = {$random(seed)} % 3;
            for (int g = 0; g < gaps; g++) begin
                in_valid = 1'b0;
                tick;
                if (out_valid !== 1'b0) t3_errors++;
                if (mismatch !== 3'b000) begin
                    if (since_reset == 0) unknown_now = 1'b1;    // before the first sample: F7
                    else t3_flag_errors++;
                end
            end
            if (unknown_now) t3_unknown_after_reset++;
            unknown_now = 1'b0;
            since_reset++;
            x_in = vec_x[n];
            in_valid = 1'b1;
            tick;
            if (out_valid !== 1'b1 || y_out !== vec_y[n]) begin
                t3_errors++;
                if (t3_errors <= 5)
                    $display("  T3 ERROR at sample %0d: expected y = %0d, got %0d (out_valid = %b)",
                             n, vec_y[n], y_out, out_valid);
            end
            if (mismatch !== 3'b000) t3_flag_errors++;
        end
        in_valid = 1'b0;
        tick;

        // ---- T4: one bit in one lane, every stored bit of every lane
        t4_trials = 0; t4_wrong = 0; t4_flag_err = 0; t4_visible = 0;
        for (int r = 0; r < N_REGS; r++) begin
            t4_visible_by_reg[r] = 0;
            t4_trials_by_reg[r] = 0;
        end
        for (int lane = 0; lane < 3; lane++)
            for (int r = 0; r < N_REGS; r++)
                for (int b = 0; b < reg_bits[r]; b++) begin
                    run_trial(1, lane, r, b);
                    t4_trials++;
                    t4_trials_by_reg[r]++;
                    t4_wrong += trial_wrong;
                    t4_flag_err += trial_flag_err;
                    if (trial_seen > 0) begin
                        t4_visible++;
                        t4_visible_by_reg[r]++;
                    end
                    if ((trial_wrong > 0 || trial_flag_err > 0) && t4_wrong + t4_flag_err <= 10)
                        $display("  T4 ERROR: lane %0d, %s bit %0d: %0d wrong outputs, %0d wrong mismatch values",
                                 lane, reg_name[r], b, trial_wrong, trial_flag_err);
                end

        // ---- T5: the same bit in lanes 0 and 1 at once
        t5_trials = 0; t5_wrong_trials = 0; t5_wrong = 0; t5_flag_err = 0; t5_blamed = 0;
        for (int r = 0; r < N_REGS; r++)
            for (int b = 0; b < reg_bits[r]; b++) begin
                run_trial(2, 0, r, b);
                t5_trials++;
                t5_wrong += trial_wrong;
                t5_flag_err += trial_flag_err;
                if (trial_wrong > 0) t5_wrong_trials++;
                if (trial_blamed_good > 0) t5_blamed++;
            end

        // ---- Results
        $display("");
        $display("T3 %s: %0d samples, %0d wrong outputs, %0d wrong mismatch values.",
                 (t3_errors == 0 && t3_flag_errors == 0) ? "PASS" : "FAIL",
                 n_vec, t3_errors, t3_flag_errors);
        if (t3_unknown_after_reset > 0)
            $display("   Note: between a reset and the first sample, mismatch was unknown or not 0 after %0d of %0d resets. Not counted as a failure; decide F7 in docs/DECISIONS.md.",
                     t3_unknown_after_reset, t3_resets);

        $display("T4 %s: %0d single-bit flips, %0d wrong outputs, %0d wrong mismatch values.",
                 (t4_wrong == 0 && t4_flag_err == 0) ? "PASS" : "FAIL",
                 t4_trials, t4_wrong, t4_flag_err);
        $display("   %0d of %0d flips changed the faulty lane's own output; the rest were hidden inside the lane.",
                 t4_visible, t4_trials);
        $display("   register: flips, of which changed the lane's output");
        for (int r = 0; r < N_REGS; r++)
            $display("     %0s: %0d, %0d", reg_name[r], t4_trials_by_reg[r], t4_visible_by_reg[r]);

        $display("T5 %s: %0d double flips, %0d of them gave wrong outputs (%0d wrong outputs in all), %0d wrong mismatch values.",
                 (t5_wrong_trials > 0 && t5_flag_err == 0) ? "PASS" : "FAIL",
                 t5_trials, t5_wrong_trials, t5_wrong, t5_flag_err);
        $display("   In %0d of them, mismatch pointed at lane 2, the healthy lane: two faulty lanes outvote it.",
                 t5_blamed);
        $finish;
    end

    initial begin
        #100ms;
        $display("TIMEOUT");
        $finish;
    end

endmodule
