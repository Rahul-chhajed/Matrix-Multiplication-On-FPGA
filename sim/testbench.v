module testbench();
    reg clk = 0;
    reg sel = 0;
    wire [6:0] seg;
    wire [3:0] an;

    localparam integer MAX_DIM = 64;
    localparam integer MAX_ELEMS = MAX_DIM * MAX_DIM;

    localparam integer N_LARGE = 1024;
    localparam integer BASE_CASE = 16;
    localparam integer DENSITY_PERCENT = 20;

    integer a_rows;
    integer a_cols;
    integer b_rows;
    integer b_cols;
    integer elems_a;
    integer elems_b;

    reg signed [31:0] matrix1_mem [0:MAX_ELEMS-1];
    reg signed [31:0] matrix2_mem [0:MAX_ELEMS-1];
    reg signed [63:0] matrixc_mem [0:MAX_ELEMS-1];

    reg signed [63:0] dot_product_dynamic;

    reg [63:0] classic_mult_dense;  
    reg [63:0] strassen_mult_dense;
    reg [63:0] classic_cycles_dense;
    reg [63:0] strassen_cycles_dense;

    reg [63:0] classic_mult_sparse;
    reg [63:0] strassen_mult_sparse;
    reg [63:0] classic_cycles_sparse;
    reg [63:0] strassen_cycles_sparse;

    integer fd1;
    integer fd2;
    integer fd_out;
    integer scan_ok;
    integer op_char_1;
    integer op_char_2;
    integer i;
    integer j;
    integer k;
    integer idx;
    integer idx2;

    reg load_error;

    function automatic [63:0] pow3;
        input integer n;
        begin
            pow3 = n * n * n;
        end
    endfunction

    function automatic [63:0] strassen_mult_count;
        input integer n;
        input integer base_case;
        integer size;
        reg [63:0] mul_factor;
        begin
            size = n;
            mul_factor = 64'd1;

            while (size > base_case) begin
                mul_factor = mul_factor * 7;
                size = size >> 1;
            end

            strassen_mult_count = mul_factor * base_case * base_case * base_case;
        end
    endfunction

    function automatic [63:0] dual_mac_cycles;
        input [63:0] mult_count;
        begin
            dual_mac_cycles = (mult_count + 1) >> 1;
        end
    endfunction

    function automatic integer percent_gain;
        input [63:0] old_v;
        input [63:0] new_v;
        begin
            if (old_v == 0) begin
                percent_gain = 0;
            end else begin
                percent_gain = ((old_v - new_v) * 100) / old_v;
            end
        end
    endfunction

    // Instantiate the top-level comparison module.
    top_compare uut (
        .clk(clk),
        .sel(sel),
        .seg(seg),
        .an(an)
    );

    // Clock: 100 MHz (10 ns period)
    always #5 clk = ~clk;

    // Separate wires to monitor internals.
    wire [7:0] acc00 = uut.acc.result00;
    wire [7:0] acc01 = uut.acc.result01;
    wire [7:0] acc10 = uut.acc.result10;
    wire [7:0] acc11 = uut.acc.result11;
    wire signed [17:0] acc_dot = uut.acc.dot_product;

    wire [7:0] norm00 = uut.norm.result00;
    wire [7:0] norm01 = uut.norm.result01;
    wire [7:0] norm10 = uut.norm.result10;
    wire [7:0] norm11 = uut.norm.result11;

    initial begin
        $dumpfile("matrix_compare.vcd");
        $dumpvars(0, testbench);

        load_error = 1'b0;
        dot_product_dynamic = 64'sd0;

        for (i = 0; i < MAX_ELEMS; i = i + 1) begin
            matrix1_mem[i] = 32'sd0;
            matrix2_mem[i] = 32'sd0;
            matrixc_mem[i] = 64'sd0;
        end

        // File format:
        // line 1: operation marker: x (matrix product) or . (dot product)
        // line 2: <rows> <cols>
        // next rows*cols lines: signed decimal values in row-major order.
        fd1 = $fopen("D:/core_z7/sim/matrix1.txt", "r");
        if (fd1 == 0) begin
            $display("ERROR: cannot open matrix1.txt");
            load_error = 1'b1;
        end else begin
            scan_ok = $fscanf(fd1, " %c", op_char_1);
            if (scan_ok != 1) begin
                $display("ERROR: matrix1 first line must be x or .");
                load_error = 1'b1;
            end

            scan_ok = $fscanf(fd1, "%d %d", a_rows, a_cols);
            if (scan_ok != 2) begin
                $display("ERROR: matrix1 header must be: <rows> <cols>");
                load_error = 1'b1;
            end
        end

        fd2 = $fopen("D:/core_z7/sim/matrix2.txt", "r");
        if (fd2 == 0) begin
            $display("ERROR: cannot open matrix2.txt");
            load_error = 1'b1;
        end else begin
            scan_ok = $fscanf(fd2, " %c", op_char_2);
            if (scan_ok != 1) begin
                $display("ERROR: matrix2 first line must be x or .");
                load_error = 1'b1;
            end

            scan_ok = $fscanf(fd2, "%d %d", b_rows, b_cols);
            if (scan_ok != 2) begin
                $display("ERROR: matrix2 header must be: <rows> <cols>");
                load_error = 1'b1;
            end
        end

        if ((op_char_1 != 8'd120) && (op_char_1 != 8'd46)) begin
            $display("ERROR: operation marker must be 'x' or '.' in matrix1.txt");
            load_error = 1'b1;
        end

        if ((op_char_2 != 8'd120) && (op_char_2 != 8'd46)) begin
            $display("ERROR: operation marker must be 'x' or '.' in matrix2.txt");
            load_error = 1'b1;
        end

        if (op_char_1 != op_char_2) begin
            $display("ERROR: operation marker mismatch between matrix1 and matrix2");
            load_error = 1'b1;
        end

        elems_a = a_rows * a_cols;
        elems_b = b_rows * b_cols;

        if ((a_rows <= 0) || (a_cols <= 0) || (b_rows <= 0) || (b_cols <= 0)) begin
            $display("ERROR: matrix dimensions must be positive");
            load_error = 1'b1;
        end

        if ((elems_a > MAX_ELEMS) || (elems_b > MAX_ELEMS)) begin
            $display("ERROR: matrix too large for MAX_DIM=%0d", MAX_DIM);
            load_error = 1'b1;
        end

        if (!load_error) begin
            for (i = 0; i < elems_a; i = i + 1) begin
                scan_ok = $fscanf(fd1, "%d", matrix1_mem[i]);
                if (scan_ok != 1) begin
                    $display("ERROR: matrix1 data count mismatch at index %0d", i);
                    load_error = 1'b1;
                end
            end

            for (i = 0; i < elems_b; i = i + 1) begin
                scan_ok = $fscanf(fd2, "%d", matrix2_mem[i]);
                if (scan_ok != 1) begin
                    $display("ERROR: matrix2 data count mismatch at index %0d", i);
                    load_error = 1'b1;
                end
            end
        end

        if (fd1 != 0) $fclose(fd1);
        if (fd2 != 0) $fclose(fd2);

        if (load_error) begin
            $display("Stopping due to matrix file load error.");
            $finish;
        end

        $display("Loaded matrix1 dimension: %0d x %0d", a_rows, a_cols);
        $display("Loaded matrix2 dimension: %0d x %0d", b_rows, b_cols);

        if (op_char_1 == 8'd120) begin
            $display("Operation selected from first line: matrix product (x)");
        end else begin
            $display("Operation selected from first line: dot product (.)");
        end

        // Keep existing hardware UUT path for 2x2 by loading top-left submatrices.
        if ((a_rows >= 2) && (a_cols >= 2) && (b_rows >= 2) && (b_cols >= 2)) begin
            uut.acc.A00 = matrix1_mem[0][7:0];
            uut.acc.A01 = matrix1_mem[1][7:0];
            uut.acc.A10 = matrix1_mem[a_cols][7:0];
            uut.acc.A11 = matrix1_mem[a_cols + 1][7:0];
            uut.acc.B00 = matrix2_mem[0][7:0];
            uut.acc.B01 = matrix2_mem[1][7:0];
            uut.acc.B10 = matrix2_mem[b_cols][7:0];
            uut.acc.B11 = matrix2_mem[b_cols + 1][7:0];

            uut.norm.A00 = matrix1_mem[0][7:0];
            uut.norm.A01 = matrix1_mem[1][7:0];
            uut.norm.A10 = matrix1_mem[a_cols][7:0];
            uut.norm.A11 = matrix1_mem[a_cols + 1][7:0];
            uut.norm.B00 = matrix2_mem[0][7:0];
            uut.norm.B01 = matrix2_mem[1][7:0];
            uut.norm.B10 = matrix2_mem[b_cols][7:0];
            uut.norm.B11 = matrix2_mem[b_cols + 1][7:0];
        end

        // Dynamic matrix multiplication if selected and inner dimensions match.
        if (op_char_1 == 8'd120) begin
            if (a_cols == b_rows) begin
                for (i = 0; i < a_rows; i = i + 1) begin
                    for (j = 0; j < b_cols; j = j + 1) begin
                        matrixc_mem[(i * b_cols) + j] = 64'sd0;
                        for (k = 0; k < a_cols; k = k + 1) begin
                            idx = (i * a_cols) + k;
                            idx2 = (k * b_cols) + j;
                            matrixc_mem[(i * b_cols) + j] = matrixc_mem[(i * b_cols) + j] + (matrix1_mem[idx] * matrix2_mem[idx2]);
                        end
                    end
                end

                fd_out = $fopen("D:/core_z7/sim/matrix_product_out.txt", "w");
                if (fd_out != 0) begin
                    $fwrite(fd_out, "%0d %0d\n", a_rows, b_cols);
                    for (i = 0; i < a_rows; i = i + 1) begin
                        for (j = 0; j < b_cols; j = j + 1) begin
                            $fwrite(fd_out, "%0d\n", matrixc_mem[(i * b_cols) + j]);
                        end
                    end
                    $fclose(fd_out);
                end

                $display("Matrix product computed: C dimension = %0d x %0d", a_rows, b_cols);
            end else begin
                $display("Matrix product skipped: A cols (%0d) != B rows (%0d)", a_cols, b_rows);
            end
        end else begin
            $display("Matrix product skipped: operation marker is '.'");
        end

        // Dot product only when selected and dimensions are identical.
        if (op_char_1 == 8'd46) begin
            if ((a_rows == b_rows) && (a_cols == b_cols)) begin
                dot_product_dynamic = 64'sd0;
                for (i = 0; i < elems_a; i = i + 1) begin
                    dot_product_dynamic = dot_product_dynamic + (matrix1_mem[i] * matrix2_mem[i]);
                end
                $display("Dynamic dot product (flattened): %0d", dot_product_dynamic);
            end else begin
                $display("Dot product skipped: dimensions differ (%0dx%0d vs %0dx%0d)", a_rows, a_cols, b_rows, b_cols);
            end
        end else begin
            $display("Dot product skipped: operation marker is 'x'");
        end

        // Large-matrix benchmark printed to simulator console.
        classic_mult_dense = pow3(N_LARGE);
        strassen_mult_dense = strassen_mult_count(N_LARGE, BASE_CASE);

        classic_cycles_dense = dual_mac_cycles(classic_mult_dense);
        strassen_cycles_dense = dual_mac_cycles(strassen_mult_dense);

        classic_mult_sparse = (classic_mult_dense * DENSITY_PERCENT * DENSITY_PERCENT) / 10000;
        strassen_mult_sparse = (strassen_mult_dense * DENSITY_PERCENT * DENSITY_PERCENT) / 10000;

        classic_cycles_sparse = dual_mac_cycles(classic_mult_sparse);
        strassen_cycles_sparse = dual_mac_cycles(strassen_mult_sparse);

        $display("\n================ Strassen vs Normal Benchmark ================");
        $display("Matrix size: %0d x %0d", N_LARGE, N_LARGE);
        $display("Sparsity model: %0d%% non-zero (ReLU-like)", DENSITY_PERCENT);
        $display("Assumption: 2 MACs per cycle\n");

        $display("[Dense]");
        $display("  Normal multiplies      : %0d", classic_mult_dense);
        $display("  Strassen multiplies    : %0d", strassen_mult_dense);
        $display("  Multiply reduction     : %0d%%", percent_gain(classic_mult_dense, strassen_mult_dense));
        $display("  Normal cycles (2 MACs) : %0d", classic_cycles_dense);
        $display("  Strassen cycles        : %0d", strassen_cycles_dense);
        $display("  Cycle gain             : %0d%%\n", percent_gain(classic_cycles_dense, strassen_cycles_dense));

        $display("[Sparse %0d%% non-zero]", DENSITY_PERCENT);
        $display("  Normal multiplies      : %0d", classic_mult_sparse);
        $display("  Strassen multiplies    : %0d", strassen_mult_sparse);
        $display("  Multiply reduction     : %0d%%", percent_gain(classic_mult_sparse, strassen_mult_sparse));
        $display("  Normal cycles (2 MACs) : %0d", classic_cycles_sparse);
        $display("  Strassen cycles        : %0d", strassen_cycles_sparse);
        $display("  Cycle gain             : %0d%%", percent_gain(classic_cycles_sparse, strassen_cycles_sparse));
        $display("==============================================================\n");

        // Existing 2x2 hardware path observation window.
        sel = 0;
        #100;

        sel = 1;
        #100;

        $display("Dot product (2x2 accelerator view): %0d", acc_dot);

        $finish;
    end
endmodule
