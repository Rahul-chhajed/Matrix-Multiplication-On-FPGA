// normal_matrix_multiplier.v
// Computes C = A * B for fixed 2x2 int8 matrices using sequential MAC.
// One result element is produced per clock cycle (state machine, 4 cycles total).
// Compatible with Vivado Verilog-2001 synthesis (no 2D reg arrays).

module normal_matrix_multiplier(
    input wire clk,
    output reg [7:0] result00,
    output reg [7:0] result01,
    output reg [7:0] result10,
    output reg [7:0] result11
);

    // Flat registers – same values as matrix_multiplier.v for direct comparison.
    reg signed [7:0] A00 = 8'sd2,  A01 = 8'sd3;
    reg signed [7:0] A10 = 8'sd0,  A11 = 8'sd4;

    reg signed [7:0] B00 = 8'sd5,  B01 = 8'sd6;
    reg signed [7:0] B10 = 8'sd0,  B11 = 8'sd8;

    reg [1:0] state = 2'd0;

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

    always @(posedge clk) begin
        case (state)
            2'd0: result00 <= sat16_to_i8((A00 * B00) + (A01 * B10));
            2'd1: result01 <= sat16_to_i8((A00 * B01) + (A01 * B11));
            2'd2: result10 <= sat16_to_i8((A10 * B00) + (A11 * B10));
            2'd3: result11 <= sat16_to_i8((A10 * B01) + (A11 * B11));
        endcase
        state <= state + 1;
    end

endmodule