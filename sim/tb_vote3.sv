`timescale 1ns / 1ps
// tb_vote3: test T2 in docs/SPEC.md.
// Drafted with Claude; checked and owned by Hirudith.
//
// Checks vote3 two ways:
//   - W = 1:  all 8 combinations of a, b, c;
//   - W = 17: 10,000 random cases, with a fixed seed.
// The expected answer is worked out differently from the formula in the spec:
// for every bit, count how many of a, b, c are 1, and expect 1 when the count is
// 2 or 3. A testbench that copied Y = AB + BC + CA could not catch a mistake in it.

module tb_vote3;

    logic        a1, b1, c1, y1;
    logic [16:0] a17, b17, c17, y17;

    vote3 #(.W(1))  dut1  (.a(a1),  .b(b1),  .c(c1),  .y(y1));
    vote3 #(.W(17)) dut17 (.a(a17), .b(b17), .c(c17), .y(y17));

    int errors = 0, seed = 20261211;

    function automatic logic [16:0] by_counting(input logic [16:0] a, b, c);
        logic [16:0] result;
        for (int i = 0; i < 17; i++) begin
            int ones;
            ones = a[i] + b[i] + c[i];
            result[i] = (ones >= 2);
        end
        return result;
    endfunction

    initial begin
        // W = 1: every combination
        for (int k = 0; k < 8; k++) begin
            {a1, b1, c1} = k[2:0];
            #1;
            if (y1 !== (int'(a1) + int'(b1) + int'(c1) >= 2)) begin
                errors++;
                $display("  ERROR (W = 1): a=%b b=%b c=%b gave y=%b", a1, b1, c1, y1);
            end
        end

        // W = 17: random cases. Most random words differ everywhere, so half of the
        // cases copy one input into another, which is how a voter is used: two
        // lanes agree and one differs in a few bits.
        for (int k = 0; k < 10000; k++) begin
            a17 = $random(seed);
            b17 = $random(seed);
            c17 = $random(seed);
            if (k % 2 == 1) begin
                b17 = a17 ^ (17'(1) << (k % 17));   // b differs from a in one bit
                c17 = a17;
            end
            #1;
            if (y17 !== by_counting(a17, b17, c17)) begin
                errors++;
                if (errors <= 10)
                    $display("  ERROR (W = 17): a=%h b=%h c=%h gave y=%h, expected %h",
                             a17, b17, c17, y17, by_counting(a17, b17, c17));
            end
        end

        if (errors == 0)
            $display("T2 PASS: all 8 one-bit cases and 10000 17-bit cases are correct.");
        else
            $display("T2 FAIL: %0d wrong results.", errors);
        $finish;
    end

endmodule
