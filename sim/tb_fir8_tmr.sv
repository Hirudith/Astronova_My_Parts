`timescale 1ns / 1ps
// tb_fir8_tmr: tests T3, T4 and T5 in docs/SPEC.md, for the two-stage fir8 (decision F8).
// Drafted with Claude, 11 Dec 2026; replaces the 1-cycle version of 11 Dec morning.
//
// T3  No fault: every output matches the Python model, at the right edge, and
//     mismatch stays 0.
// T4  One flipped bit in one lane, for every stored bit of every lane except the
//     18 always-0 bits per lane (decision S1). Passes when no output is ever wrong,
//     and mismatch names the faulty lane exactly when that lane's output word
//     differs from the other two.
// T5  The same bit flipped in lanes 0 and 1 at once. Passes when wrong outputs
//     appear: two faulty copies outvote the good one, the limit of TMR.
//
// How a bit is flipped (SPEC.md section 6): read the register, force it to the
// same value with one bit inverted, release it at once. It keeps the wrong value
// until the circuit next writes it, like an upset. Nothing is added to the circuit.
//
// The stored bits are found by name, so this file must match fir8.sv:
//   lanes lane0, lane1, lane2; in each lane x1 ... x7 (16 bits), half_a_q and
//   half_b_q (30 bits), valid_1 (1), y_out (16), out_valid (1): 190 bits.
// If a register is renamed in fir8.sv, rename it in FLIP_IN below as well.
//
// Each fault trial: reset, then the 24 samples of sim/vectors/fir_trial.txt, each
// followed by one idle cycle. Most bits are flipped just after sample 12 is taken,
// so the half-sums then hold sample 12's products and the stored samples hold
// samples 5 to 11: every one of them can affect the next result. y_out and
// out_valid are flipped one edge later, while they show sample 12's result, and
// checked at once; flipped earlier, the circuit would overwrite them unseen.
//
// mismatch before the first result after a reset: fir8 does not clear y_out, so
// the flags were unknown (X) there in simulation. Since decision F7, fir8 clears y_out at reset, so they should be 0. They are
// checked from the first result on; T3 reports the earlier ones as a note.

module tb_fir8_tmr;

    localparam int LATENCY = 2;                // edges from a sample to its result (F8)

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

    // ---------------------------------------------------------------- fault sites
    localparam int N_REGS = 12;
    string reg_name  [N_REGS];
    int    reg_bits  [N_REGS];
    int    first_bit [N_REGS];               // S1: the lowest 9 bits of the half-sums are always 0
    initial begin                             // filled one by one: Icarus refuses '{...} lists
        reg_name[0]  = "x1";       reg_name[1]  = "x2";       reg_name[2]  = "x3";
        reg_name[3]  = "x4";       reg_name[4]  = "x5";       reg_name[5]  = "x6";
        reg_name[6]  = "x7";       reg_name[7]  = "half_a_q"; reg_name[8]  = "half_b_q";
        reg_name[9]  = "valid_1";  reg_name[10] = "y_out";    reg_name[11] = "out_valid";
        for (int r = 0; r < N_REGS; r++) begin
            reg_bits[r]  = (r <= 6 || r == 10) ? 16 : (r == 7 || r == 8) ? 30 : 1;
            first_bit[r] = (r == 7 || r == 8) ? 9 : 0;
        end
    end

    logic [15:0] tmp16;
    logic [29:0] tmp30;
    logic        tmp1;

    `define FLIP16(R) begin tmp16 = R ^ (16'd1 << b); force R = tmp16; release R; end
    `define FLIP30(R) begin tmp30 = R ^ (30'd1 << b); force R = tmp30; release R; end
    `define FLIP1(R)  begin tmp1 = ~R; force R = tmp1; release R; end
    `define FLIP_IN(L) \
        case (r) \
            0:  `FLIP16(dut.L.x1) \
            1:  `FLIP16(dut.L.x2) \
            2:  `FLIP16(dut.L.x3) \
            3:  `FLIP16(dut.L.x4) \
            4:  `FLIP16(dut.L.x5) \
            5:  `FLIP16(dut.L.x6) \
            6:  `FLIP16(dut.L.x7) \
            7:  `FLIP30(dut.L.half_a_q) \
            8:  `FLIP30(dut.L.half_b_q) \
            9:  `FLIP1(dut.L.valid_1) \
            10: `FLIP16(dut.L.y_out) \
            11: `FLIP1(dut.L.out_valid) \
        endcase

    task automatic flip(input int lane, input int r, input int b);
        case (lane)
            0: `FLIP_IN(lane0)
            1: `FLIP_IN(lane1)
            2: `FLIP_IN(lane2)
        endcase
    endtask

    function automatic logic [16:0] lane_word(input int lane);
        return (lane == 0) ? word0 : (lane == 1) ? word1 : word2;
    endfunction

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

    // ---------------------------------------------------------------- one edge, checked
    // What should come out, edge by edge (as in tb_fir8): entry LATENCY-1 is due now.
    logic               due_valid [0:LATENCY-1];
    logic signed [15:0] due_y     [0:LATENCY-1];
    bit                 armed;                // a result has come out since the last reset

    int wrong, flag_err, seen, blamed_good, unknown_before_first;

    task automatic clear_due;
        for (int i = 0; i < LATENCY; i++) begin due_valid[i] = 1'b0; due_y[i] = '0; end
        armed = 1'b0;
    endtask

    // Check what is on the outputs now against what is due now.
    // mode 0: no fault; 1: fault in `lane`; 2: the same fault in lanes 0 and 1
    task automatic check(input int mode, input int lane);
        logic [2:0] want;
        if (out_valid !== due_valid[LATENCY-1]) wrong++;
        else if (due_valid[LATENCY-1] && y_out !== due_y[LATENCY-1]) wrong++;
        if (due_valid[LATENCY-1]) armed = 1'b1;

        want = 3'b000;
        if (mode == 1 && lane_word(lane) !== lane_word(lane == 0 ? 1 : 0)) begin
            want[lane] = 1'b1;                // the two healthy lanes agree; compare with one
            seen++;
        end
        if (mode == 2 && word2 !== word0) begin
            want[2] = 1'b1;                   // lanes 0 and 1 outvote the healthy lane 2
            blamed_good++;
        end
        if (armed) begin
            if (mismatch !== want) flag_err++;
        end else if (mismatch !== 3'b000) begin
            unknown_before_first++;
        end
    endtask

    // One clock edge with the inputs already set: record what this edge should
    // produce LATENCY edges from now, then check what is due now.
    task automatic step(input int mode, input int lane, input logic taken,
                        input logic signed [15:0] y_expected);
        tick;
        for (int i = LATENCY-1; i > 0; i--) begin
            due_valid[i] = due_valid[i-1];
            due_y[i]     = due_y[i-1];
        end
        due_valid[0] = taken;
        due_y[0]     = y_expected;
        check(mode, lane);
    endtask

    task automatic do_reset;
        in_valid = 1'b0;
        for (int i = 1; i < LATENCY; i++) step(0, 0, 1'b0, '0);   // let results in flight out
        rst = 1'b1;
        tick;
        tick;
        rst = 1'b0;
        clear_due();
    endtask

    // ---------------------------------------------------------------- one fault trial
    int trial_wrong, trial_flag, trial_seen, trial_blamed;

    task automatic inject(input int mode, input int lane, input int r, input int b);
        if (mode == 1) flip(lane, r, b);
        if (mode == 2) begin flip(0, r, b); flip(1, r, b); end
    endtask

    task automatic run_trial(input int mode, input int lane, input int r, input int b);
        bit late;
        // y_out and out_valid are flipped while they hold a finished result (and
        // checked at once); everything else just after a sample is taken.
        late = (r == 10 || r == 11);
        wrong = 0; flag_err = 0; seen = 0; blamed_good = 0;
        do_reset();
        for (int n = 0; n < TRIAL_N; n++) begin
            x_in = trial_x[n];
            in_valid = 1'b1;
            step(mode, lane, 1'b1, trial_y[n]);          // sample n is taken here
            if (n == INJECT_AT && !late) inject(mode, lane, r, b);
            in_valid = 1'b0;
            step(mode, lane, 1'b0, '0);                   // idle cycle: result n comes out here
            if (n == INJECT_AT && late) begin
                inject(mode, lane, r, b);
                #1;
                check(mode, lane);
            end
        end
        for (int i = 0; i < LATENCY; i++) step(mode, lane, 1'b0, '0);
        trial_wrong = wrong; trial_flag = flag_err; trial_seen = seen; trial_blamed = blamed_good;
    endtask

    // ---------------------------------------------------------------- the three tests
    string vec_path, trial_path;
    int t3_wrong, t3_flag, t3_unknown, t3_outputs, gaps, seed;
    int t4_trials, t4_wrong, t4_flag, t4_visible, t4_skipped;
    int t4_trials_by_reg [N_REGS], t4_visible_by_reg [N_REGS];
    int t5_trials, t5_wrong_trials, t5_wrong, t5_flag, t5_blamed;

    initial begin
        clear_due();
        if (!$value$plusargs("VECTORS=%s", vec_path))  vec_path   = "sim/vectors/fir_vectors.txt";
        if (!$value$plusargs("TRIAL=%s", trial_path))  trial_path = "sim/vectors/fir_trial.txt";
        load(vec_path, 1'b0);
        load(trial_path, 1'b1);
        #1;

        // ---- T3: no fault, the full vector set with 0 to 2 idle cycles between samples
        seed = 20261211;
        wrong = 0; flag_err = 0; unknown_before_first = 0; t3_outputs = 0;
        for (int n = 0; n < n_vec; n++) begin
            if (vec_rst[n] == 1) do_reset();
            gaps = {$random(seed)} % 3;
            for (int g = 0; g < gaps; g++) begin
                in_valid = 1'b0;
                step(0, 0, 1'b0, '0);
            end
            x_in = vec_x[n];
            in_valid = 1'b1;
            step(0, 0, 1'b1, vec_y[n]);
        end
        in_valid = 1'b0;
        for (int i = 0; i < LATENCY; i++) step(0, 0, 1'b0, '0);
        t3_wrong = wrong; t3_flag = flag_err; t3_unknown = unknown_before_first;

        // ---- T4: one bit in one lane, every stored bit except the always-0 ones (S1)
        t4_trials = 0; t4_wrong = 0; t4_flag = 0; t4_visible = 0; t4_skipped = 0;
        for (int r = 0; r < N_REGS; r++) begin
            t4_trials_by_reg[r] = 0;
            t4_visible_by_reg[r] = 0;
            t4_skipped += 3 * first_bit[r];
        end
        for (int lane = 0; lane < 3; lane++)
            for (int r = 0; r < N_REGS; r++)
                for (int b = first_bit[r]; b < reg_bits[r]; b++) begin
                    run_trial(1, lane, r, b);
                    t4_trials++;
                    t4_trials_by_reg[r]++;
                    t4_wrong += trial_wrong;
                    t4_flag  += trial_flag;
                    if (trial_seen > 0) begin
                        t4_visible++;
                        t4_visible_by_reg[r]++;
                    end
                    if ((trial_wrong > 0 || trial_flag > 0) && t4_wrong + t4_flag <= 10)
                        $display("  T4 ERROR: lane %0d, %0s bit %0d: %0d wrong outputs, %0d wrong mismatch values",
                                 lane, reg_name[r], b, trial_wrong, trial_flag);
                end

        // ---- T5: the same bit in lanes 0 and 1 at once
        t5_trials = 0; t5_wrong_trials = 0; t5_wrong = 0; t5_flag = 0; t5_blamed = 0;
        for (int r = 0; r < N_REGS; r++)
            for (int b = first_bit[r]; b < reg_bits[r]; b++) begin
                run_trial(2, 0, r, b);
                t5_trials++;
                t5_wrong += trial_wrong;
                t5_flag  += trial_flag;
                if (trial_wrong > 0)  t5_wrong_trials++;
                if (trial_blamed > 0) t5_blamed++;
            end

        // ---- Results
        $display("");
        $display("T3 %s: %0d samples, %0d wrong outputs or timing, %0d wrong mismatch values.",
                 (t3_wrong == 0 && t3_flag == 0) ? "PASS" : "FAIL", n_vec, t3_wrong, t3_flag);
        if (t3_unknown > 0)
            $display("   Note: before the first result after a reset, mismatch was unknown or not 0 in %0d cycles. Not a failure; see decision F7.",
                     t3_unknown);
        $display("T4 %s: %0d single-bit flips (%0d always-0 bits left out, decision S1), %0d wrong outputs, %0d wrong mismatch values.",
                 (t4_wrong == 0 && t4_flag == 0) ? "PASS" : "FAIL", t4_trials, t4_skipped, t4_wrong, t4_flag);
        $display("   %0d of %0d flips changed the faulty lane's own output word; the rest were hidden inside the lane.",
                 t4_visible, t4_trials);
        $display("   register: flips, of which changed the lane's output word");
        for (int r = 0; r < N_REGS; r++)
            $display("     %0s: %0d, %0d", reg_name[r], t4_trials_by_reg[r], t4_visible_by_reg[r]);
        $display("T5 %s: %0d double flips, %0d of them gave wrong outputs (%0d wrong outputs in all), %0d wrong mismatch values.",
                 (t5_wrong_trials > 0 && t5_flag == 0) ? "PASS" : "FAIL",
                 t5_trials, t5_wrong_trials, t5_wrong, t5_flag);
        $display("   In %0d of them, mismatch pointed at lane 2, the healthy lane: two faulty lanes outvote it.",
                 t5_blamed);
        $finish;
    end

    initial begin
        #200ms;
        $display("TIMEOUT");
        $finish;
    end

endmodule
