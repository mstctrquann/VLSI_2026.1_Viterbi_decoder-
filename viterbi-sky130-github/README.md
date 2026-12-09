# Viterbi K=3 · flow SKY130

Gói này chứa 16 cấu hình Viterbi đã chạy trên EDABK để đối chiếu RTL, tái lập synthesis và physical design, hoặc demo layout post-route. Thiết kế nhận codeword 16 bit và xuất dữ liệu giải mã 8 bit qua giao thức enable/done. Cấu hình dùng làm mốc là **spread**, chu kỳ 4,98 ns.

## Cấu trúc

| Tệp hoặc thư mục | Nội dung |
|---|---|
| variants/<tên>/rtl/ | Verilog của biến thể đó |
| variants/<tên>/profile.json | Chu kỳ, mật độ core, clock gating, CTS và các tham số của lượt thử |
| variants/<tên>/tb/, data/, sdc/ | Testbench và reference model, vector vào/ra, ràng buộc thời gian |
| variants/<tên>/tcl/ | Tcl cho Genus, MMMC, Innovus, pin assignment, Xcelium và IMC |
| variants/<tên>/run_flow.sh | Thứ tự các stage của flow Cadence |
| flow.py | Lệnh chạy QuestaSim, Xcelium RTL hoặc flow Cadence theo tên biến thể |
| reference_results.json | Số liệu lịch sử từ Innovus trên EDABK. Trường historical_flow_status giữ trạng thái của flow cũ |
| demo.sh | Xem PPA, xác minh checkpoint hoặc mở layout bằng Innovus |
| runs/ | Thư mục phát sinh khi chạy, mỗi lượt có mã riêng |

Thư mục nguồn của OPT_14 và OPT_15 đời đầu không còn tại đường dẫn EDABK đã dùng trước đây. Gói bắt đầu từ các snapshot ver5_compact còn lưu được và gồm cả bản đối chứng không đạt.

Các phiên bản được đóng gói độc lập để đọc được đúng RTL và Tcl đã dùng cho từng lượt. Các đường dẫn PDK và thiết lập license được cấu hình bên ngoài gói.

## Các nhóm biến thể

- Mốc và thử nghiệm compact floorplan gồm ver5_compact, ver5_compact_pins và spread. Bản ver5_compact giữ lại để đối chiếu với các lỗi routing đã quan sát.
- Thử clock gating cho PMU/BMU gồm pmu_gate và pmu_bmu_gate.
- Thử density và CTS gồm spread_small_cts, spread_relaxed_cts, energy_density84 và energy_skew.
- Thử gating controller gồm cg_infer, cg_controller, cg_idle_enable và cg_idle_compact.
- Thử datapath ACS/PMU gồm acs_select_add, acs_shared_carry và pmu_data_mask.

## Kiểm chứng RTL bằng QuestaSim

Cần Python 3.10 trở lên và các lệnh vlib, vlog, vsim trên PATH. Chạy từ thư mục chứa flow.py. Trên Windows có thể chạy trực tiếp trong PowerShell.

    python flow.py list
    python flow.py questa spread
    python flow.py questa acs_select_add

Script biên dịch RTL và testbench vào work library riêng cho từng lượt, truyền chu kỳ và hai file vector, rồi kiểm tra bộ đếm Total Checks, Passed và Failed trong testbench.log. Với testbench trong gói, kết quả đầy đủ là 1.374/1.374 kiểm tra, 0 lỗi. Dòng EXHAUSTIVE: checked=65536 của testbench là chuỗi in cố định khi pass. Dùng bộ đếm thực để xác nhận kết quả. File waves.wlf nằm cùng log và có thể mở bằng QuestaSim.

## Kiểm chứng RTL bằng Xcelium

Cần xrun trên PATH cùng môi trường license của máy đang dùng. Lượt RTL độc lập dùng cùng RTL, testbench, chu kỳ và vector với QuestaSim.

    python3 flow.py xcelium spread

Xem testbench.log và wave.vcd trong RUN_DIRECTORY được in ra khi bắt đầu. Để sinh coverage IMC và chạy mô phỏng SDF sau synthesis hoặc sau routing, dùng flow Cadence bên dưới.

## Synthesis bằng Genus và physical design bằng Innovus

Chạy trên Linux với Bash, Tcl, Python, Genus, Innovus, Xcelium và IMC trên PATH. Lượt tham chiếu dùng Genus 21.19, Innovus 21.19 và Xcelium 24.09. Nạp môi trường tool và license do máy CAD cung cấp, sau đó đặt FLOW_PDK_ROOT tới thư viện SKY130 SCL 9T tương thích. Cấu trúc mà Tcl sử dụng gồm:

    lib/sky130_tt_1.8_25_nldm.lib
    lib/sky130_ss_1.62_125_nldm.lib
    lib/sky130_ff_1.98_0_nldm.lib
    lef/sky130_scl_9T.tlef
    lef/sky130_scl_9T.lef
    pgv/tech_pgv/techonly.cl/qrcTechFile_RCgen
    gds/sky130_scl_9T.gds
    verilog/sky130_scl_9T.v

Ví dụ chạy từ thư mục của gói:

    export FLOW_PDK_ROOT=/path/to/sky130_scl_9T
    python3 flow.py cadence spread --stop-after genus
    python3 flow.py cadence spread --stop-after innovus
    python3 flow.py cadence spread

Mỗi lệnh tạo một lượt mới. Lệnh dừng tại Genus vẫn chạy RTL và coverage trước để tạo VCD cho synthesis. Lệnh dừng tại Innovus chạy thêm mô phỏng SDF của netlist synthesis để cung cấp VCD cho Innovus. Lệnh đầy đủ tiếp tục chạy route_min/route_max và kiểm tra cuối. Có thể dừng ngay sau coverage bằng --stop-after coverage_report.

| Bước | Script Tcl | Đầu ra chính trong RUN_DIRECTORY |
|---|---|---|
| RTL và coverage | xcelium_script.tcl, coverage_report.tcl | simulation/rtl/, reports/coverage/ |
| Genus | genus_script.tcl, set_env.tcl | genus/outputs/ chứa netlist, SDC, SDF, database. Báo cáo trong genus/reports/ |
| Mô phỏng sau synthesis | xcelium_script.tcl | simulation/syn_min/ và simulation/syn_max/ |
| Innovus | innovus_script.tcl, mmmc.tcl, pin_assignment.tcl | innovus/outputs/ chứa DEF, GDS, SDF, SPEF và netlist. Checkpoint tại innovus/checkpoints/routed |
| Mô phỏng sau routing | xcelium_script.tcl | simulation/route_min/ và simulation/route_max/ |
| Đánh giá | run_flow.sh | status.json, reports/validation.log, innovus/reports/ |

Tần số mục tiêu được tính từ chu kỳ đặt và phải lớn hơn 200 MHz. Diện tích die lấy từ bbox vật lý của Innovus và phải nhỏ hơn 7.000 µm². Kiểm tra cuối còn yêu cầu tổng power dưới 1,5 mW, setup và hold đạt, DRC và kết nối sạch, cùng các kiểm tra testbench và coverage. Các lượt thử đối chứng có thể hoàn tất routing nhưng vẫn bị đánh giá fail. syn_min và syn_max dùng SDF TT của synthesis. Hai lượt route dùng SDF của thiết kế sau trích xuất. Flow này kết thúc tại kiểm tra sau routing.

## Xem báo cáo hoặc demo layout

Dùng đúng RUN_DIRECTORY của một lượt Cadence đầy đủ vừa chạy. Ví dụ trong Bash:

    run="runs/spread/<run-id>"
    bash demo.sh report "$run"
    bash demo.sh check "$run"
    bash demo.sh layout "$run"

report in PPA, clock gating, timing, DRC, kết nối và bộ đếm testbench. check khôi phục checkpoint trong chế độ batch. layout dùng cùng checkpoint và cần phiên đồ họa Linux có DISPLAY. Khi demo xong, đóng cửa sổ hoặc gõ exit trong Tcl console Innovus.

## Đưa lên GitHub

Thư mục này là cây mã nguồn để commit. Git bỏ qua runs/, waveform, log và các định dạng PDK/layout phát sinh. Bạn có thể mở terminal từ đây, khởi tạo repo riêng và xem trước danh sách tệp sẽ stage.

    git init
    git add -n -- .
