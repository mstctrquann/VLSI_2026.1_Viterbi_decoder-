# Viterbi ver1–ver5

Gói độc lập để nhóm chạy mô phỏng RTL ngay trên máy cá nhân. Mỗi version có một thư mục RTL riêng và dùng cùng testbench 26 testcase. Chọn một version mỗi lần compile vì các version dùng chung tên top module viterbi_top.

| Version | RTL | Chế độ khởi tạo PM | Điểm khác biệt |
|---|---|---|---|
| ver1 | ver1/rtl | Phạt trạng thái khởi đầu | RTL gốc |
| ver2 | ver2/rtl | Phạt trạng thái khởi đầu | Thu gọn path metric và thay đổi ACS butterfly, survivor memory |
| ver3 | ver3/rtl | [0, 0, 0, 0] | Path metric 3 bit |
| ver4 | ver4/rtl | [0, 0, 0, 0] | RTL giống ver3; khác biệt lịch sử nằm ở cấu hình synthesis và clock gating |
| ver5 | ver5/rtl | [0, 0, 0, 0] | FSM Gray, cô lập comparator đầu ra và bỏ reset ở một số thanh ghi datapath |

tb/ chứa testbench chung. vectors/ dùng cho ver1–ver2; vectors/pm0/ dùng cho ver3–ver5. Script run.py tự đặt VECTOR_DIR, PM_ZERO và VER. Bao gồm bộ dataset, bộ diverse và đầy đủ 65.536 codeword 16 bit mà testbench đọc trực tiếp.

## 1. Chuẩn bị trên Windows

1. Giải nén ZIP vào thư mục bạn có quyền ghi. Mở PowerShell tại thư mục chứa run.py.
2. Cài Python 3.10 trở lên. Kiểm tra bằng python --version. Nếu máy dùng Python launcher, thay python bằng py -3 trong các lệnh bên dưới. [Hướng dẫn Python trên Windows](https://docs.python.org/3/using/windows.html)
3. Cài QuestaSim hoặc Questa–Altera FPGA Starter Edition có license hợp lệ. Starter Edition dùng license miễn phí cấp qua Altera Self-Service Licensing Center. Làm theo hướng dẫn của Altera để cài và thiết lập license trên máy mình. [Trang Questa của Altera](https://www.altera.com/developers/software/modelsim) · [Hướng dẫn license](https://www.altera.com/support/licensing)
4. Thêm thư mục chứa vlib.exe, vlog.exe và vsim.exe vào PATH. Ví dụ cho phiên PowerShell hiện tại:

       $env:Path = "C:\EDA\questa_fse\win64;" + $env:Path
       Get-Command vlib, vlog, vsim
       vsim -version

   Thay đường dẫn ví dụ bằng thư mục cài trên máy bạn. Nếu dùng coverage, kiểm tra thêm Get-Command vcover. Mô phỏng RTL này chạy tại máy cá nhân với Python, simulator và license của máy đó.

## 2. Chạy QuestaSim

Trong PowerShell, tại thư mục chứa run.py:

    python .\run.py questa ver1
    python .\run.py questa ver5
    python .\run.py questa all

Trên Linux có QuestaSim và license, dùng python3 run.py questa all. Script in RUN_DIRECTORY và tạo mỗi lượt chạy trong runs/<version>/<run-id>/. Mở testbench.log để xem kết quả từng testcase và lỗi scoreboard. Mỗi version dự kiến hiển thị 26/26 testcase, 71.391/71.391 checks và 0 lỗi.

Để xuất coverage DUT và xem dạng sóng:

    python .\run.py questa ver5 --coverage --wave

Trong RUN_DIRECTORY của lượt đó, coverage.txt chứa báo cáo code coverage và coverage.ucdb là database của Questa. waves.wlf là file dạng sóng. Để mở trong GUI, đứng tại thư mục lượt chạy và dùng:

    vsim -view waves.wlf

Trong cửa sổ GUI, mở Wave và thêm các tín hiệu của tb_viterbi_top/u_dut. Tùy chọn --wave ghi tín hiệu trong cả bộ kiểm thử, nên tệp có thể lớn.

Nếu máy báo thiếu lệnh, kiểm tra PATH và tên lệnh bằng Get-Command. Nếu biên dịch xong nhưng vsim lỗi license, mở testbench.log và kiểm tra lại thiết lập license cục bộ. Nếu scoreboard báo lỗi nạp vector, giữ nguyên cấu trúc thư mục sau khi giải nén và chạy qua run.py để script chọn đúng bộ golden.

## 3. Chạy Xcelium

Trên máy Linux có cài Xcelium và license, nạp môi trường cài đặt của máy rồi chạy:

    xrun -version
    python3 run.py xcelium ver3
    python3 run.py xcelium all

Lượt RTL dùng đúng testbench, vector và bộ đếm của lệnh Questa. Xem testbench.log trong RUN_DIRECTORY.

## 4. Synthesis và layout ver5 bằng Cadence

ver5/cadence/ chứa **cấu hình spread** cho Genus, Innovus, Xcelium và IMC. Đây là phần dùng khi máy Linux cá nhân có cài các công cụ Cadence, license hợp lệ và bộ SKY130 SCL 9T tương thích. Mô phỏng RTL các mục trên chạy riêng. Gói cung cấp flow physical cho ver5.

Thư mục FLOW_PDK_ROOT cần có các tệp sau:

    lib/sky130_tt_1.8_25_nldm.lib
    lib/sky130_ss_1.62_125_nldm.lib
    lib/sky130_ff_1.98_0_nldm.lib
    lef/sky130_scl_9T.tlef
    lef/sky130_scl_9T.lef
    pgv/tech_pgv/techonly.cl/qrcTechFile_RCgen
    gds/sky130_scl_9T.gds
    verilog/sky130_scl_9T.v

#### Giải nén PDK130nm.zip trên máy cá nhân

Nhận PDK130nm.zip qua kênh chia sẻ được phép của nhóm. Chép ZIP vào thư mục Downloads của **máy Linux chạy Cadence**. Nếu bạn tải ZIP xuống Windows trước, hãy chép ZIP sang máy Linux cá nhân hoặc máy ảo Linux chứa Cadence. Các lệnh dưới đây dùng bản ZIP cục bộ và không cần phiên SSH tới EDABK.

Mở Bash **tại thư mục viterbi-ver1-ver5** trong repo, nạp môi trường license và PATH của bản cài Cadence trên máy đó, rồi chạy:

```bash
zip="$HOME/Downloads/PDK130nm.zip"
mkdir -p "$HOME/eda"
unzip -n "$zip" -d "$HOME/eda"
export FLOW_PDK_ROOT="$HOME/eda/PDK130nm"
python3 PDK130nm/package_pdk.py "$FLOW_PDK_ROOT"
command -v genus innovus xrun imc tclsh python3 flock
```

Nếu ZIP nằm ở nơi khác, sửa biến zip. Archive đã có thư mục gốc PDK130nm/ nên đích giải nén là thư mục cha (ví dụ $HOME/eda). FLOW_PDK_ROOT phải trỏ thẳng tới nơi có lib/, lef/, pgv/, gds/ và verilog/, không trỏ tới ZIP hay thư mục cha. Tùy chọn -n giữ tệp đã tồn tại; nếu bước kiểm tra báo thiếu tệp hoặc sai SHA-256, hãy giải nén vào một thư mục cha mới rồi đặt lại FLOW_PDK_ROOT.

Chạy lệnh python3 run.py cadence ver5 trong cùng terminal để dùng cấu hình vừa đặt, hoặc chạy từng stage theo mục bên dưới. Khi mở terminal mới, đặt lại FLOW_PDK_ROOT trước khi chạy. [Danh mục tệp và công cụ đóng gói PDK130nm](PDK130nm/README.md)

#### Chạy, dừng và tiếp tục trên cùng thư mục

Chạy các khối lệnh theo thứ tự trong cùng một terminal Bash. Biến run giữ đường dẫn của lượt chạy. Lệnh đầu tạo thư mục mới. Các lệnh --resume dùng lại đầu ra trước đó của các stage đã PASS.

**1. Xcelium RTL và coverage — slide 11**

    run="$PWD/runs/ver5/slide-demo-$(date +%Y%m%d-%H%M%S)"
    python3 run.py cadence ver5 --run-dir "$run" --stop-after coverage_report
    less "$run/logs/rtl.log"
    less "$run/reports/coverage/coverage.json"
    bash demo.sh waves "$run" rtl

Để dừng ngay sau Xcelium RTL, đổi coverage_report thành rtl ở lệnh đầu, rồi gọi --resume "$run" --stop-after coverage_report khi cần IMC. VCD RTL nằm trong simulation/rtl/wave.vcd và được Genus đọc khi tối ưu.

**2. Genus synthesis — slide 03–10**

    python3 run.py cadence ver5 --resume "$run" --stop-after genus
    less "$run/genus/reports/viterbi_top_rpqor.rpt"
    less "$run/genus/reports/viterbi_top_rptiming.rpt"
    bash demo.sh genus "$run"

Genus chạy syn_generic, syn_map và syn_opt, rồi lưu netlist, SDC, SDF và database vào genus/outputs/. Lệnh demo.sh genus mở database và gọi gui_show. Trên terminal chỉ có chữ, dùng bash demo.sh genus-check "$run" để thử đọc database ở chế độ batch.

**3. Xcelium sau Genus — slide 11**

    python3 run.py cadence ver5 --resume "$run" --stop-after syn_max
    less "$run/logs/syn_max.log"
    bash demo.sh waves "$run" syn_max

Lệnh này chạy syn_min và syn_max còn thiếu. Có thể dừng sớm tại syn_min để xem log MIN trước. Hai lượt dùng SDF TT do Genus tạo. Innovus dùng simulation/syn_max/wave.vcd để tính activity.

**4. Innovus physical design — slide 12–23**

    python3 run.py cadence ver5 --resume "$run" --stop-after innovus
    less "$run/innovus/reports/postroute_setup.rpt"
    less "$run/innovus/reports/postroute_hold.rpt"
    less "$run/innovus/reports/drc.rpt" "$run/innovus/reports/connectivity.rpt"
    less "$run/innovus/reports/power.rpt"
    bash demo.sh layout "$run"

Innovus chạy từ floorplan đến routing và lưu checkpoint tại innovus/checkpoints/routed. Các báo cáo pre-CTS và post-CTS cũng nằm trong innovus/reports/. Lệnh demo.sh layout gọi Innovus ở chế độ đồ họa và mở checkpoint đó. Dùng bash demo.sh check "$run" để khôi phục checkpoint ở chế độ batch.

**5. Xcelium sau routing và kiểm tra cuối — slide 11, 25**

    python3 run.py cadence ver5 --resume "$run"
    less "$run/logs/route_min.log" "$run/logs/route_max.log"
    less "$run/reports/validation.log"
    bash demo.sh report "$run"
    bash demo.sh waves "$run" route_max

Nếu muốn xem từng mô phỏng, thêm --stop-after route_min hoặc --stop-after route_max rồi gọi lại --resume "$run" để tổng hợp. status.json có trạng thái từng stage. PARTIAL nghĩa là đã dừng theo tùy chọn. PASS sau kiểm tra cuối xác nhận toàn bộ flow đạt. Resume dùng thư mục đã dừng sạch và kiểm tra lại cấu hình cùng checksum nguồn. Sau một lỗi hoặc gián đoạn giữa stage, xem log và bắt đầu lượt mới bằng --run-dir khác.

Để chạy tự động toàn bộ ngay từ đầu, dùng python3 run.py cadence ver5. Các lệnh GUI cần phiên đồ họa Linux có DISPLAY. Đóng Genus bằng exit trong Tcl console, đóng SimVision bằng File → Exit và đóng Innovus bằng exit trong Tcl console khi xem xong. Script GUI làm việc trong thư mục tạm, còn báo cáo và checkpoint nằm trong run đã chọn.

#### Lệnh GUI tương ứng

Trong Genus, mở terminal đồ họa bằng **genus** (không dùng cờ -no_gui) rồi nhập tại Tcl prompt. Thay đường dẫn dưới đây bằng đường dẫn thực của lượt chạy:

    read_db {/duong/dan/run/genus/outputs/viterbi_top.db}
    gui_show

Từ Bash, có thể mở trực tiếp dạng sóng và layout bằng các lệnh sau:

    simvision "$run/simulation/syn_max/wave.vcd"
    innovus -stylus -db "$run/innovus/checkpoints/routed"

Các lệnh demo.sh ở trên tự chọn tệp và đặt working directory tạm để giữ log GUI riêng với log batch.

#### Đầu ra và workload của cấu hình spread

Luồng Cadence giữ testbench riêng dưới ver5/cadence/tb/ với 1.374 checks và cửa sổ VCD của spread. Lệnh RTL ở mục 2–3 dùng testbench chung với 71.391 checks. Cả hai dùng cùng RTL ver5. Báo cáo spread tham chiếu là 200,803 MHz, die 6.817,33 µm² và 0,734376 mW post-route trên bộ công cụ và PDK đã dùng trước đó.

### Đối chiếu thứ tự script với slide Cadence

Các chú thích `Slide …` trong script dùng số mục của file **Slide-Cadence-Commands-Chi-Tiet(3) (1).html**. Đọc run_flow.sh trước để thấy thứ tự gọi tool. Mở các Tcl và SDC bên dưới để theo dõi tới từng nhóm lệnh.

| Thứ tự chạy | Slide | Script và lệnh chính | Đầu ra hoặc bàn giao |
|---|---|---|---|
| 1. Khởi tạo | 02, 02B–02C | run.py → ver5/cadence/run_flow.sh → design.env, tool_env.sh, set_env.tcl. Chọn profile, PDK và thư mục của lượt chạy | Cấu hình tool, RTL, Liberty/LEF/QRC và đường dẫn đầu ra |
| 2. RTL và coverage | 11, 11B | xcelium_script.tcl ở stage rtl và coverage_report.tcl qua IMC. Xcelium chạy testbench bằng xrun | simulation/rtl/wave.vcd cho Genus và reports/coverage/ |
| 3. Đọc và ràng buộc thiết kế | 03–06 | genus_script.tcl đọc Liberty và RTL, chạy elaborate và check_design. viterbi_top.sdc đặt clock, uncertainty, I/O delay, driving cell và tải đầu ra | Design đã elaborate và timing_intent.rpt |
| 4. Synthesis | 07–10 | genus_script.tcl chạy syn_generic → syn_map → đọc activity RTL → syn_opt. Xuất báo cáo, database, netlist, SDC và SDF | genus/reports/ và genus/outputs/ |
| 5. Mô phỏng netlist Genus | 11 | xcelium_script.tcl ở syn_min và syn_max, nạp cell model và SDF TT | simulation/syn_max/wave.vcd cho Innovus |
| 6. Nạp thiết kế vật lý | 12 | innovus_script.tcl và mmmc.tcl. read_mmmc → read_physical → read_netlist → init_design | Thiết kế vật lý với setup SS và hold FF |
| 7. Floorplan, pin và nguồn | 13–16B | create_floorplan, connect_global_net, pin_assignment.tcl với edit_pin, add_rings, add_stripes và route_special | Die/core, pin trên met3 và mạng VDD/VSS |
| 8. Placement và CTS | 17–18B | place_opt_design, time_design -pre_cts, create_clock_tree_spec, ccopt_design, opt_design và time_design sau CTS | Các báo cáo pre-CTS, post-CTS setup và hold |
| 9. Routing và kiểm tra | 19–21 | route_design -global_detail, opt_design -post_route cho setup/hold, add_fillers, check_drc và check_connectivity | Timing post-route, drc.rpt và connectivity.rpt |
| 10. Power, RC và xuất layout | 22–23 | Đọc lại VCD, report_power, extract_rc trong khối export, write_parasitics, write_db, write_stream và write_sdf | Power/activity, SPEF, DEF, netlist, GDSII, SDF và checkpoint routed |
| 11. Mô phỏng layout và tổng hợp | 11, 25 | xcelium_script.tcl ở route_min và route_max, sau đó run_flow.sh đọc báo cáo để đánh giá. demo.sh mở lại checkpoint hoặc gọi demo_report.py | status.json, reports/validation.log và kết quả TB sau routing |

**Thiết lập của spread.** Genus dùng Liberty TT, chu kỳ 4,98 ns và độ bất định 0,10 ns. Clock gating dùng latch và logic rời, theo cấu hình loại ICGX1. Innovus dùng pin met3 và power tính từ VCD của syn_max trên thiết kế sau routing. Setup dùng Liberty SS, hold dùng FF. Báo cáo power tham chiếu dùng view setup SS. Khi đối chiếu ví dụ trong slide, xem thông số thực tại profile.json, design.env, SDC, MMMC và Tcl thay đổi tương ứng.

**Các nhánh minh họa trong slide.** Slide 10–10C có DFT, Modus ATPG và Conformal LEC. Slide 22B có Tempus STA và Pegasus LVS. Slide 24 có macro LEF abstract và ETM. Đây là các luồng riêng. Trong gói này, write_lef_library xuất thư viện cell LEF, và kiểm tra cuối dựa trên timing/DRC/kết nối trong Innovus cùng testbench Xcelium. Các ảnh, log ví dụ và phiên hỏi đáp trong slide 25–26 là tài liệu tra cứu.
