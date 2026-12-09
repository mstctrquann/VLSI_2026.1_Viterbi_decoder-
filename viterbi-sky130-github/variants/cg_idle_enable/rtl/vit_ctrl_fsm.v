module vit_ctrl_fsm (
    input  wire       clk,
    input  wire       rstn,
    input  wire       viterbi_enable,
    output wire       fsm_init_en,
    output wire       fsm_step_en,
    output wire       fsm_update,
    output wire       fsm_output_en,
    output reg  [2:0] fsm_cnt,
    output wire       fsm_re_en,
    output reg        fsm_output_done
);

    localparam [1:0] S_IDLE       = 2'b00;
    localparam [1:0] S_PIPE_RUN   = 2'b01;
    localparam [1:0] S_PIPE_DRAIN = 2'b11;
    localparam [1:0] S_OUTPUT     = 2'b10;

    reg [1:0] state;
    reg [1:0] next_state;

    assign fsm_init_en   = (state == S_IDLE) && viterbi_enable;
    assign fsm_step_en   = fsm_init_en || (state == S_PIPE_RUN);
    assign fsm_update    = state[0];
    assign fsm_output_en = (state == S_OUTPUT);
    assign fsm_re_en     = fsm_cnt[2] || fsm_cnt[1];

    always @(*) begin
        next_state = state;
        case (state)
            S_IDLE: begin
                if (viterbi_enable) begin
                    next_state = S_PIPE_RUN;
                end
            end

            S_PIPE_RUN: begin
                if (fsm_cnt == 3'd6) begin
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

    // In idle, keep the clock stopped unless a frame starts or done must clear.
    wire controller_enable = (state != S_IDLE) || viterbi_enable || fsm_output_done;
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            state           <= S_IDLE;
            fsm_cnt         <= 3'd0;
            fsm_output_done <= 1'b0;
        end else if (controller_enable) begin
            state           <= next_state;
            fsm_output_done <= fsm_output_en;
            case (state)
                S_IDLE: begin
                    fsm_cnt <= 3'd0;
                end

                S_PIPE_RUN: begin
                    if (fsm_cnt < 3'd6) begin
                        fsm_cnt <= fsm_cnt + 3'd1;
                    end
                end

                default: begin
                    fsm_cnt <= 3'd0;
                end
            endcase
        end
    end

endmodule
