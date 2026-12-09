module vit_ctrl_fsm (
    input  wire clk,
    input  wire rstn,
    input  wire viterbi_enable,
    output wire fsm_init_en,
    output wire fsm_step_en,
    output wire fsm_shift,
    output wire fsm_update,
    output wire fsm_output_en,
    output reg  fsm_output_done
);

    localparam [1:0] S_IDLE       = 2'd0;
    localparam [1:0] S_PIPE_RUN   = 2'd1;
    localparam [1:0] S_PIPE_DRAIN = 2'd2;
    localparam [1:0] S_OUTPUT     = 2'd3;

    reg [1:0] state;
    reg [1:0] next_state;
    reg [2:0] cnt;

    assign fsm_init_en   = (state == S_IDLE) && viterbi_enable;
    assign fsm_step_en   = fsm_init_en || (state == S_PIPE_RUN);
    assign fsm_shift     = (state == S_PIPE_RUN);
    assign fsm_update    = (state == S_PIPE_RUN) || (state == S_PIPE_DRAIN);
    assign fsm_output_en = (state == S_OUTPUT);

    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE: begin
                if (viterbi_enable) begin
                    next_state = S_PIPE_RUN;
                end
            end

            S_PIPE_RUN: begin
                if (cnt == 3'd6) begin
                    next_state = S_PIPE_DRAIN;
                end
            end

            S_PIPE_DRAIN: begin
                next_state = S_OUTPUT;
            end

            S_OUTPUT: begin
                next_state = S_IDLE;
            end

            default: begin
                next_state = S_IDLE;
            end
        endcase
    end

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            state           <= S_IDLE;
            cnt             <= 3'd0;
            fsm_output_done <= 1'b0;
        end else begin
            state           <= next_state;
            fsm_output_done <= fsm_output_en;
            case (state)
                S_IDLE: begin
                    cnt <= 3'd0;
                end

                S_PIPE_RUN: begin
                    if (cnt < 3'd6) begin
                        cnt <= cnt + 3'd1;
                    end
                end

                default: begin
                    cnt <= 3'd0;
                end
            endcase
        end
    end

endmodule
