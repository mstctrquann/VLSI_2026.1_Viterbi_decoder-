module vit_input_psu (
    input  wire        clk,
    input  wire        rstn,
    input  wire        fsm_init_en,
    input  wire [2:0]  fsm_cnt,
    input  wire [15:0] input_data,
    output wire [1:0]  i_data
);

    reg [13:0] input_buf;
    reg [1:0]  buf_sym;

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            input_buf <= 14'd0;
        end else if (fsm_init_en) begin
            input_buf <= input_data[13:0];
        end
    end

    always @(*) begin
        case (fsm_cnt)
            3'd0:    buf_sym = input_buf[13:12];
            3'd1:    buf_sym = input_buf[11:10];
            3'd2:    buf_sym = input_buf[9:8];
            3'd3:    buf_sym = input_buf[7:6];
            3'd4:    buf_sym = input_buf[5:4];
            3'd5:    buf_sym = input_buf[3:2];
            default: buf_sym = input_buf[1:0];
        endcase
    end

    assign i_data = fsm_init_en ? input_data[15:14] : buf_sym;

endmodule
