# PDK130nm · SKY130 SCL 9T

Thư mục này chứa tám view của bộ SKY130 SCL 9T 0.0.3 mà flow Cadence ver5 sử dụng. Các tệp được lưu ở dạng giải nén để dùng trực tiếp sau khi clone repo.

Từ thư mục viterbi-ver1-ver5:

    export FLOW_PDK_ROOT="$PWD/PDK130nm"
    (cd "$FLOW_PDK_ROOT" && sha256sum -c SHA256SUMS)

Liberty TT/SS/FF nằm trong lib/, technology LEF và cell LEF trong lef/, RC trong pgv/, GDS của cell trong gds/, và mô hình mô phỏng trong verilog/. Giữ đúng cấu trúc này khi chạy Genus, Innovus và Xcelium. [Các lệnh Cadence](../README.md#4-flow-cadence-ver5--chạy-trực-tiếp-từng-công-cụ)

Các view được trích nguyên byte từ PDK130nm.zip đã kiểm chứng trên EDABK. Technology LEF giữ nguyên thông báo bản quyền và Apache 2.0. Bản văn giấy phép đi kèm nằm ở [LICENSE-Apache-2.0.txt](LICENSE-Apache-2.0.txt). [Thông báo SKY130 của SkyWater cho bộ Cadence](https://ir.skywatertechnology.com/news/news-details/2023/SkyWater-Announces-Availability-of-Cadence-Open-Source-PDK-and-Reference-Design-for-SkyWaters-130-nm-Process/default.aspx)
