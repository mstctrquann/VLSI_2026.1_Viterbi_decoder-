module viterbi_top (
    input  wire        clk,
    input  wire        rstn,
    input  wire        viterbi_enable,
    input  wire [15:0] input_data,
    output wire [7:0]  output_data,
    output wire        output_done
);

    wire       fsm_init_en;
    wire       fsm_step_en;
    wire       fsm_update;
    wire       fsm_output_en;
    wire [2:0] fsm_cnt;
    wire       fsm_re_en;
    wire [1:0] i_data;
    wire [1:0] bm_00;
    wire [1:0] bm_11;
    wire [1:0] bm_01;
    wire [1:0] bm_10;
    wire [3:0] pm_prev_s0;
    wire [3:0] pm_prev_s1;
    wire [3:0] pm_prev_s2;
    wire [3:0] pm_prev_s3;
    wire [3:0] pm_s0;
    wire [3:0] pm_s1;
    wire [3:0] pm_s2;
    wire [3:0] pm_s3;
    wire       dec_s0;
    wire       dec_s1;
    wire       dec_s2;
    wire       dec_s3;
    wire [5:0] hist_hi_s0;
    wire [5:0] hist_hi_s1;
    wire [5:0] hist_hi_s2;
    wire [5:0] hist_hi_s3;

    vit_ctrl_fsm u_controller (
        .clk             (clk),
        .rstn            (rstn),
        .viterbi_enable  (viterbi_enable),
        .fsm_init_en     (fsm_init_en),
        .fsm_step_en     (fsm_step_en),
        .fsm_update      (fsm_update),
        .fsm_output_en   (fsm_output_en),
        .fsm_cnt         (fsm_cnt),
        .fsm_re_en       (fsm_re_en),
        .fsm_output_done (output_done)
    );

    vit_input_psu u_piso_mux (
        .clk         (clk),
        .rstn        (rstn),
        .fsm_init_en (fsm_init_en),
        .fsm_cnt     (fsm_cnt),
        .input_data  (input_data),
        .i_data      (i_data)
    );

    vit_bmu u_bmu_pipe1 (
        .clk         (clk),
        .rstn        (rstn),
        .fsm_step_en (fsm_step_en),
        .i_data      (i_data),
        .bm_00       (bm_00),
        .bm_11       (bm_11),
        .bm_01       (bm_01),
        .bm_10       (bm_10)
    );

    vit_acsu u_acsu (
        .bm_00      (bm_00),
        .bm_11      (bm_11),
        .bm_01      (bm_01),
        .bm_10      (bm_10),
        .pm_prev_s0 (pm_prev_s0),
        .pm_prev_s1 (pm_prev_s1),
        .pm_prev_s2 (pm_prev_s2),
        .pm_prev_s3 (pm_prev_s3),
        .pm_s0      (pm_s0),
        .pm_s1      (pm_s1),
        .pm_s2      (pm_s2),
        .pm_s3      (pm_s3),
        .dec_s0     (dec_s0),
        .dec_s1     (dec_s1),
        .dec_s2     (dec_s2),
        .dec_s3     (dec_s3)
    );

    vit_pmu u_pmu (
        .clk         (clk),
        .rstn        (rstn),
        .fsm_init_en (fsm_init_en),
        .fsm_update  (fsm_update),
        .pm_s0       (pm_s0),
        .pm_s1       (pm_s1),
        .pm_s2       (pm_s2),
        .pm_s3       (pm_s3),
        .pm_prev_s0  (pm_prev_s0),
        .pm_prev_s1  (pm_prev_s1),
        .pm_prev_s2  (pm_prev_s2),
        .pm_prev_s3  (pm_prev_s3)
    );

    vit_smu_re u_re (
        .clk        (clk),
        .rstn       (rstn),
        .fsm_re_en  (fsm_re_en),
        .dec_s0     (dec_s0),
        .dec_s1     (dec_s1),
        .dec_s2     (dec_s2),
        .dec_s3     (dec_s3),
        .hist_hi_s0 (hist_hi_s0),
        .hist_hi_s1 (hist_hi_s1),
        .hist_hi_s2 (hist_hi_s2),
        .hist_hi_s3 (hist_hi_s3)
    );

    vit_output_psu u_psu (
        .clk           (clk),
        .rstn          (rstn),
        .fsm_output_en (fsm_output_en),
        .pm_s0         (pm_prev_s0),
        .pm_s1         (pm_prev_s1),
        .pm_s2         (pm_prev_s2),
        .pm_s3         (pm_prev_s3),
        .hist_hi_s0    (hist_hi_s0),
        .hist_hi_s1    (hist_hi_s1),
        .hist_hi_s2    (hist_hi_s2),
        .hist_hi_s3    (hist_hi_s3),
        .output_data   (output_data)
    );

endmodule
