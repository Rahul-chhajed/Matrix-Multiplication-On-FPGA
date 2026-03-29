`timescale 1ns / 1ps

module strassen_benchmark_tb;
    localparam int N_LARGE = 1024;   // ~1000, power-of-two for Strassen recursion
    localparam int N_SMALL = 64;     // runnable behavioral benchmark inside simulator
    localparam int BASE_CASE = 16;   // Strassen switches to normal at this tile size

    // ReLU-like sparsity model: many zeros after activation.
    localparam int DENSITY_PERCENT = 20; // 20% non-zero, 80% zeros

    longint unsigned classic_mult_dense;
    longint unsigned strassen_mult_dense;
    longint unsigned classic_cycles_dense;
    longint unsigned strassen_cycles_dense;

    longint unsigned classic_mult_sparse;
    longint unsigned strassen_mult_sparse;
    longint unsigned classic_cycles_sparse;
    longint unsigned strassen_cycles_sparse;

    int classic_time_small_dense;
    int strassen_time_small_dense;
    int classic_time_small_sparse;
    int strassen_time_small_sparse;

    function automatic longint unsigned pow3(input int n);
        longint unsigned nn;
        begin
            nn = n;
            pow3 = nn * nn * nn;
        end
    endfunction

    function automatic longint unsigned strassen_mult_count(input int n, input int base_case);
        begin
            if (n <= base_case) begin
                strassen_mult_count = pow3(n);
            end else begin
                strassen_mult_count = 7 * strassen_mult_count(n >> 1, base_case);
            end
        end
    endfunction

    function automatic longint unsigned dual_mac_cycles(input longint unsigned mult_count);
        begin
            // Two MAC units: two multiply-accumulate operations per cycle.
            dual_mac_cycles = (mult_count + 1) >> 1;
        end
    endfunction

    function automatic int percent_gain(input longint unsigned old_v, input longint unsigned new_v);
        begin
            if (old_v == 0) begin
                percent_gain = 0;
            end else begin
                percent_gain = int'(((old_v - new_v) * 100) / old_v);
            end
        end
    endfunction

    task automatic run_behavioral_small(
        input int n,
        input int density_percent,
        output int classic_t,
        output int strassen_t
    );
        int i;
        int j;
        int k;
        int active_a;
        int active_b;
        longint unsigned effective_mult;
        longint unsigned strassen_effective_mult;
        longint unsigned c;

        begin
            // Deterministic pseudo-random sparsity activity.
            classic_t = 0;
            for (i = 0; i < n; i = i + 1) begin
                for (j = 0; j < n; j = j + 1) begin
                    for (k = 0; k < n; k = k + 1) begin
                        active_a = (($urandom % 100) < density_percent) ? 1 : 0;
                        active_b = (($urandom % 100) < density_percent) ? 1 : 0;
                        if (active_a && active_b) begin
                            classic_t = classic_t + 1;
                        end
                    end
                end
            end

            // Model two MACs in hardware by converting operation count to cycles.
            effective_mult = classic_t;
            classic_t = int'((effective_mult + 1) >> 1);

            // Strassen effective multiplies for this n with same sparsity scaling.
            strassen_effective_mult = (strassen_mult_count(n, BASE_CASE) * density_percent * density_percent) / 10000;
            c = (strassen_effective_mult + 1) >> 1;
            strassen_t = int'(c);
        end
    endtask

    initial begin
        $display("\n================ Strassen vs Normal Benchmark ================");
        $display("Matrix size (large): %0d x %0d", N_LARGE, N_LARGE);
        $display("Matrix size (small simulation model): %0d x %0d", N_SMALL, N_SMALL);
        $display("Sparsity model: %0d%% non-zero (ReLU-like)", DENSITY_PERCENT);
        $display("Assumption: 2 MACs/cycle in hardware\n");

        // Dense model
        classic_mult_dense = pow3(N_LARGE);
        strassen_mult_dense = strassen_mult_count(N_LARGE, BASE_CASE);

        classic_cycles_dense = dual_mac_cycles(classic_mult_dense);
        strassen_cycles_dense = dual_mac_cycles(strassen_mult_dense);

        // Sparse model (zero-skip approximate)
        classic_mult_sparse = (classic_mult_dense * DENSITY_PERCENT * DENSITY_PERCENT) / 10000;
        strassen_mult_sparse = (strassen_mult_dense * DENSITY_PERCENT * DENSITY_PERCENT) / 10000;

        classic_cycles_sparse = dual_mac_cycles(classic_mult_sparse);
        strassen_cycles_sparse = dual_mac_cycles(strassen_mult_sparse);

        $display("[ESTIMATE] Dense operation count");
        $display("  Normal multiplies   : %0d", classic_mult_dense);
        $display("  Strassen multiplies : %0d", strassen_mult_dense);
        $display("  Reduction           : %0d%%", percent_gain(classic_mult_dense, strassen_mult_dense));
        $display("  Normal cycles (2MAC): %0d", classic_cycles_dense);
        $display("  Strassen cycles     : %0d", strassen_cycles_dense);
        $display("  Cycle gain          : %0d%%\n", percent_gain(classic_cycles_dense, strassen_cycles_dense));

        $display("[ESTIMATE] Sparse operation count (%0d%% non-zero)", DENSITY_PERCENT);
        $display("  Normal multiplies   : %0d", classic_mult_sparse);
        $display("  Strassen multiplies : %0d", strassen_mult_sparse);
        $display("  Reduction           : %0d%%", percent_gain(classic_mult_sparse, strassen_mult_sparse));
        $display("  Normal cycles (2MAC): %0d", classic_cycles_sparse);
        $display("  Strassen cycles     : %0d", strassen_cycles_sparse);
        $display("  Cycle gain          : %0d%%\n", percent_gain(classic_cycles_sparse, strassen_cycles_sparse));

        // Small runnable model to show simulation-side comparison quickly.
        run_behavioral_small(N_SMALL, 100, classic_time_small_dense, strassen_time_small_dense);
        run_behavioral_small(N_SMALL, DENSITY_PERCENT, classic_time_small_sparse, strassen_time_small_sparse);

        $display("[SMALL SIM MODEL @ %0d x %0d]", N_SMALL, N_SMALL);
        $display("  Dense (100%% non-zero):");
        $display("    Normal 2MAC cycles model   : %0d", classic_time_small_dense);
        $display("    Strassen 2MAC cycles model : %0d", strassen_time_small_dense);
        $display("    Gain                       : %0d%%", percent_gain(classic_time_small_dense, strassen_time_small_dense));

        $display("  Sparse (%0d%% non-zero):", DENSITY_PERCENT);
        $display("    Normal 2MAC cycles model   : %0d", classic_time_small_sparse);
        $display("    Strassen 2MAC cycles model : %0d", strassen_time_small_sparse);
        $display("    Gain                       : %0d%%", percent_gain(classic_time_small_sparse, strassen_time_small_sparse));

        $display("\nNOTE: This benchmark reports arithmetic/cycle model estimates.");
        $display("      Vivado compile elapsed time depends on synthesis/impl complexity too.");
        $display("==============================================================\n");

        $finish;
    end
endmodule
