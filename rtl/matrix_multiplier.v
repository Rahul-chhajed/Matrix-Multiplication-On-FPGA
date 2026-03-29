module matrix_multiplier(
    input wire clk,
    output reg signed [17:0] dot_product,
    output reg [7:0] result00,
    output reg [7:0] result01,
    output reg [7:0] result10,
    output reg [7:0] result11
);

    // int8 operands (signed) to match quantized inference data.
    reg signed [7:0] A00 = 8'sd2,  A01 = 8'sd3;
    reg signed [7:0] A10 = 8'sd0,  A11 = 8'sd4;

    reg signed [7:0] B00 = 8'sd5,  B01 = 8'sd6;
    reg signed [7:0] B10 = 8'sd0,  B11 = 8'sd8;

    reg [1:0] phase = 2'd0;
    reg signed [15:0] mac0_acc = 16'sd0;
    reg signed [15:0] mac1_acc = 16'sd0;

    reg signed [7:0] strassen00; 
    reg signed [7:0] strassen01;
    reg signed [7:0] strassen10;
    reg signed [7:0] strassen11;

    reg [3:0] zero_count;
    reg sparse_enable;

    reg signed [15:0] m1;
    reg signed [15:0] m2;
    reg signed [15:0] m3;
    reg signed [15:0] m4;
    reg signed [15:0] m5;
    reg signed [15:0] m6;
    reg signed [15:0] m7;

    function signed [15:0] mul_sparse;
        input signed [7:0] x;
        input signed [7:0] y;
        begin
            if ((x == 8'sd0) || (y == 8'sd0)) begin
                mul_sparse = 16'sd0;
            end else begin

                mul_sparse = x * y;
            end
        end
    endfunction

    function signed [7:0] sat16_to_i8;
        input signed [15:0] v;
        begin
            if (v > 16'sd127) begin
                sat16_to_i8 = 8'sd127;
            end else if (v < -16'sd128) begin
                sat16_to_i8 = -8'sd128;
            end else begin
                sat16_to_i8 = v[7:0];
            end
        end
    endfunction

    always @(*) begin
        zero_count = 4'd0;
        if (A00 == 8'sd0) zero_count = zero_count + 1'b1;
        if (A01 == 8'sd0) zero_count = zero_count + 1'b1;
        if (A10 == 8'sd0) zero_count = zero_count + 1'b1;
        if (A11 == 8'sd0) zero_count = zero_count + 1'b1;
        if (B00 == 8'sd0) zero_count = zero_count + 1'b1;
        if (B01 == 8'sd0) zero_count = zero_count + 1'b1;
        if (B10 == 8'sd0) zero_count = zero_count + 1'b1;
        if (B11 == 8'sd0) zero_count = zero_count + 1'b1;

        // Route sparse workloads through Strassen when at least half the elements are zero.
        sparse_enable = (zero_count >= 4'd4);
    end

    always @(*) begin
        m1 = mul_sparse(A00 + A11, B00 + B11);
        m2 = mul_sparse(A10 + A11, B00);
        m3 = mul_sparse(A00, B01 - B11);
        m4 = mul_sparse(A11, B10 - B00);
        m5 = mul_sparse(A00 + A01, B11);
        m6 = mul_sparse(A10 - A00, B00 + B01);
        m7 = mul_sparse(A01 - A11, B10 + B11);

        strassen00 = sat16_to_i8(m1 + m4 - m5 + m7);
        strassen01 = sat16_to_i8(m3 + m5);
        strassen10 = sat16_to_i8(m2 + m4);
        strassen11 = sat16_to_i8(m1 - m2 + m3 + m6);
    end

    always @(posedge clk) begin
        // Dot product of flattened A and B matrices: [A00 A01 A10 A11] . [B00 B01 B10 B11]
        dot_product <= (A00 * B00) + (A01 * B01) + (A10 * B10) + (A11 * B11);

        if (sparse_enable) begin
            result00 <= strassen00;
            result01 <= strassen01;
            result10 <= strassen10;
            result11 <= strassen11;
            phase <= 2'd0;
        end else begin
            // Two MAC lanes operate in parallel: first on row0, then row1.
            case (phase)
                2'd0: begin
                    mac0_acc <= A00 * B00;
                    mac1_acc <= A00 * B01;
                    phase <= 2'd1;
                end
                2'd1: begin
                    result00 <= sat16_to_i8(mac0_acc + (A01 * B10));
                    result01 <= sat16_to_i8(mac1_acc + (A01 * B11));
                    phase <= 2'd2;
                end
                2'd2: begin
                    mac0_acc <= A10 * B00;
                    mac1_acc <= A10 * B01;
                    phase <= 2'd3;
                end
                default: begin
                    result10 <= sat16_to_i8(mac0_acc + (A11 * B10));
                    result11 <= sat16_to_i8(mac1_acc + (A11 * B11));
                    phase <= 2'd0;
                end
            endcase
        end
    end

endmodule
