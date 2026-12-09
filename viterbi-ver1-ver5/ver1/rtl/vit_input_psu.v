module vit_input_psu (
    input  wire        clk,
    input  wire        rstn,
    input  wire        fsm_init_en,
    input  wire        fsm_shift,
    input  wire [15:0] input_data,
    output wire [1:0]  i_data
);

    reg  [13:0] piso_reg;
    wire [1:0]  piso_head;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            piso_reg <= 14'd0;
        end else if (fsm_init_en) begin
            piso_reg <= input_data[13:0];
        end else if (fsm_shift) begin
            piso_reg <= {piso_reg[11:0], 2'b00};
        end
    end

    assign piso_head = piso_reg[13:12];
    assign i_data    = fsm_init_en ? input_data[15:14] : piso_head;

endmodule
