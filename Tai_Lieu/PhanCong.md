# DT24 – Phân công và nghiệm thu

[Kế hoạch và quy tắc R1–R6](KeHoach.md) · [Đề bài](HQTCSDL.pdf)

Mỗi thành viên phải là tác giả chính của ít nhất một thủ tục, hàm hoặc trigger. Bảng dưới đây chỉ rõ ai viết, bàn giao gì và dùng kết quả nào để nghiệm thu.

**Mục tiêu chung.** Phòng thực hành cần quản lý từng lần mượn máy. Nhóm phải chứng minh PostgreSQL vừa kiểm soát việc sửa phiếu, vừa ghi nhận thay đổi cấu trúc và chặn xóa bảng ngoài giờ. Đọc [ví dụ PM01](KeHoach.md) trước khi làm và dùng [yêu cầu đề bài](YeuCau.md) khi kiểm tra.

**Cách bắt đầu song song**

1. Hậu tạo dữ liệu nhỏ. Cùng lúc, Tú thử quy tắc bảo trì trên CSDL riêng, Uy chuẩn bị mẫu nhật ký. Toàn và Trang phác thảo đầu vào, đầu ra dự kiến.
2. Khi Hậu gửi tên cột, kiểu và khóa, Toàn lập phiếu. Trang đọc đúng phiếu đó. Uy dùng dữ liệu thử riêng để kiểm tra việc xóa phiếu.
3. Tú ghép các phần của tệp 06. Uy chạy lại các ca trong tệp 07 và ghi kết quả thật. Nếu ca sai, gửi tác giả mã ca, câu lệnh và kết quả để sửa rồi thử lại.

## 1. Trách nhiệm chính

**Nhánh làm việc cố định** · Tú → `tu` · Hậu → `hau` · Toàn → `toan` · Trang → `trang` · Uy → `uy`.

Mỗi người chỉ push code lên nhánh của mình và mở Pull Request vào `main` để Tú kiểm tra, tích hợp. Giữ nhánh sau khi ghép. Xem [hướng dẫn Git từng bước](../README.md#làm-việc-chung-trên-github).

| Người | Sản phẩm bàn giao và đối tượng đứng tên | Cách kiểm tra khi nhận bàn giao |
| --- | --- | --- |
| Tú (nhóm trưởng) | Chốt phạm vi, quy ước và thứ tự chạy. Viết `evt_chan_drop_table` trên `sql_drop`. Duyệt tích hợp, `README`, mục 1, 6, 7 và mục 5 cùng Uy. | `DROP TABLE` bị từ chối ngoài giờ, bảng và dữ liệu còn nguyên. Trong giờ, cùng lệnh chạy được. Repo chạy từ CSDL trống. |
| Hậu | Thiết kế ERD và ràng buộc, sinh dữ liệu, viết `trg_kiem_tra_cap_thiet_bi` (`BEFORE INSERT`). Phụ trách mục 2, 3 và phần trigger này ở mục 4. | Đủ 20 thiết bị và 200 phiếu. Phiếu hợp lệ được cấp thiết bị, thiết bị ngừng sử dụng bị từ chối. Bàn giao tên bảng, cột và khóa. |
| Toàn | Viết `sp_lap_phieu_muon`, `sp_gia_han_phieu`, `sp_tra_thiet_bi` và `trg_bao_ve_phieu_muon` (`BEFORE UPDATE`). Phụ trách mục 4 phần thủ tục và trigger này. | Lập phiếu cho một thiết bị thành công. Nếu thiết bị đang được mượn, hệ thống từ chối và không tạo thêm phiếu. Gia hạn và trả theo mã phiếu. |
| Trang | Viết `fn_so_ngay_qua_han`, `fn_ds_phieu_qua_han`, `fn_thong_ke_nhom_thiet_bi`. Làm 6 truy vấn, view và materialized view. Phụ trách các phần này ở mục 4. | Có hàm vô hướng và hàm trả bảng. Kiểm tra số liệu với dữ liệu mẫu, nêu lý do chọn volatility và demo `REFRESH MATERIALIZED VIEW`. |
| Uy | Viết `evt_ghi_nhat_ky_ddl` (`ddl_command_end`), `trg_nhat_ky_xoa_phieu` (`AFTER DELETE`). Tổng hợp kiểm thử, log DDL và đối chiếu trigger, sao lưu và phục hồi. Phụ trách phần tương ứng ở mục 4, 5. | Có nhật ký đối chiếu với ≥ 10 lệnh DDL thành công, thông báo lỗi và truy vấn xác nhận bảng còn dữ liệu ở ca bị chặn, kết quả phục hồi từ .backup và bảng so sánh. |

Bảng phân công chính thức. Bổ sung họ tên, MSSV, đối tượng đứng tên và mục báo cáo. Cả nhóm thống nhất tỷ lệ đóng góp dựa trên phần bàn giao thực tế và xác nhận bảng trước khi nộp.

## 2. Dữ liệu dùng chung cho buổi đầu

Cả nhóm dùng chung ví dụ này để nói về cùng một dữ liệu. Các mã dưới đây dùng để minh họa. Hậu gửi mã mẫu và kiểu dữ liệu thật khi hoàn thành lược đồ.

> Ví dụ PM01 bên dưới dùng để giải thích nghiệp vụ. Khi demo với dữ liệu thật của tệp 02, TB01 đã có phiếu mở 196 của NM01. Hãy dùng TB08 cho ca mượn mới.

Dữ liệu ban đầu. Người mượn NM01. Máy chiếu TB01 đang sử dụng và đang rảnh. Máy chiếu TB02 đã ngừng sử dụng.

Thao tác. NM01 mượn TB01 và nhận phiếu PM01. Thử mượn lại TB01 khi phiếu còn mở thì bị từ chối. Gia hạn PM01 rồi trả TB01. Sau khi trả, TB01 có thể được mượn lại.

Mốc để Trang tính thử. Nếu PM01 có hạn 15/12 và đến ngày 17/12 vẫn chưa trả, kết quả mong đợi là quá hạn 2 ngày. Dùng hai mốc này để thử hàm. Khi chạy `CALL`, có thể dùng ngày hiện tại của CSDL.

Hậu gửi ERD, khóa, cột, dữ liệu mẫu và hai bảng quản trị cho cả nhóm. Toàn công bố chữ ký `CALL` và cách trả lỗi để Trang dùng dữ liệu nhất quán, Uy viết test. Tú và Uy chốt cách ghi nhận `DROP`, tên trường nhật ký và phạm vi command tag ngay ở lần thử kỹ thuật đầu tiên.

Lần họp đầu. Hậu cho xem dữ liệu mẫu. Toàn chạy một `CALL`. Trang chạy một `SELECT`. Uy mở một dòng nhật ký. Tú chạy một ca `DROP` bị chặn. Mỗi người nói rõ mình đã làm gì và còn cần ai gửi dữ liệu.

## 3. Danh sách việc theo thành viên

### Tú – Chặn xóa bảng và ghép kết quả của cả nhóm

- [ ] Mở trước. Phần `evt_chan_drop_table` trong [06_triggers.sql](../src/06_triggers.sql). Thử trên `drop_table_lab` với hai bảng `maintenance_windows` và `drop_test_table`, rồi chốt cách dùng bảng nhật ký với Uy trước khi ghép.
- [ ] Làm thử và bàn giao. Chạy cùng lệnh `DROP TABLE` hai lần. Ngoài giờ thì lưu lỗi và `SELECT` chứng minh bảng còn dữ liệu. Trong giờ thì kiểm tra bảng đã mất. Gửi hai kết quả cho Uy. Sau khi nhận các khối 06 và ca thử, chạy cả bộ 01–07 trên `equipment_loans` trống.

**R6 · Kiểm tra đúng nguyên nhân bị chặn.** Dùng cùng tài khoản có quyền xóa và cùng bảng thử. Nếu lỗi là thiếu quyền hoặc bảng chưa tồn tại, ca đó chưa chứng minh được quy tắc giờ bảo trì.

| Đối tượng | Ca hợp lệ | Ca vi phạm |
| --- | --- | --- |
| `evt_chan_drop_table` | Trong giờ, xóa được bảng thử và tra lại tên bảng cho kết quả NULL | Ngoài giờ, lỗi nêu quy tắc bảo trì. Đọc lại được đúng dữ liệu ban đầu |

Thử thêm đúng giờ bắt đầu và đúng giờ kết thúc. Khi tích hợp, cùng Uy phân biệt dòng ghi tại `sql_drop` với dòng ghi tại `ddl_command_end`. Gửi Uy giờ CSDL, khung giờ, lệnh, lỗi và kết quả kiểm tra. Khi vấn đáp, giải thích vì sao thời điểm kết thúc không thuộc khung cho phép.

### Hậu – Tạo nơi lưu dữ liệu

- [ ] Mở trước. [01_schema.sql](../src/01_schema.sql) và [02_data.sql](../src/02_data.sql). Bắt đầu với `borrowers`, `equipment_categories`, `equipment` và `loans`, rồi hoàn thiện đủ 7 bảng theo danh sách.
- [ ] Làm thử. Tạo 1 người, 1 nhóm và 2 thiết bị như ví dụ. Ghi một phiếu mượn thử và `SELECT` để thấy phiếu nối đúng người và thiết bị. Trong [06_triggers.sql](../src/06_triggers.sql), viết trigger kiểm tra thiết bị lúc thêm phiếu. Thử TB01 được chấp nhận và TB02 bị chặn.
- [ ] Gửi cả nhóm. Hai file SQL, phần trigger của mình và bảng tên cột, kiểu, khóa. Kèm dữ liệu mẫu để Toàn gọi thủ tục, Trang viết truy vấn và Uy chạy ca thử. Hoàn thiện 20 thiết bị và 200 phiếu sau khi luồng nhỏ chạy được.

**R1 · Phân biệt máy còn hoạt động và máy đang rảnh.** TB01 hoạt động nhưng có thể đang được mượn. TB02 đã ngừng hoạt động nên dù không ai mượn vẫn phải từ chối.

| Đối tượng | Ca hợp lệ | Ca vi phạm |
| --- | --- | --- |
| `trg_kiem_tra_cap_thiet_bi` | Thêm trực tiếp một phiếu cho TB01 còn rảnh, thấy đúng người và máy | Thêm phiếu cho TB02, nhận lỗi và không phát sinh phiếu |

Gửi Toàn và Trang một bảng mô tả tên cột, kiểu, khóa, giá trị mẫu và cách nhận biết phiếu chưa trả. Gửi Tú và Uy định nghĩa hai bảng quản trị. Để Toàn thử lập phiếu, chuẩn bị lại TB01 ở trạng thái rảnh. Khi vấn đáp, giải thích vì sao chỉ mục duy nhất chỉ áp dụng cho phiếu chưa trả.

### Toàn – Biến thao tác mượn, gia hạn, trả thành lệnh `CALL`

- [ ] Mở trước. [04_procedures.sql](../src/04_procedures.sql). Lấy tên cột và mã mẫu từ Hậu. Làm từng thủ tục và `SELECT` lại bảng `loans` sau mỗi `CALL` để thấy thay đổi.
- [ ] Một là lập phiếu. Nhận mã người mượn, mã một thiết bị và số ngày mượn. Tạo phiếu, trả mã phiếu. Thử mượn lại TB01 khi đang bận và xác nhận số phiếu không tăng.
- [ ] Hai là gia hạn. Nhận mã phiếu và số ngày thêm. Hạn trả đổi, thời điểm trả vẫn để trống. Thử gia hạn phiếu đã trả để thấy lỗi.
- [ ] Ba là trả thiết bị. Ghi thời điểm trả vào phiếu. Thử một mã phiếu trước, sau đó hai mã để hiểu vòng `FOREACH`. Thử trả lại cùng phiếu để thấy lỗi.
- [ ] Gửi Uy và Tú. Ba ví dụ `CALL` có kết quả, các ca lỗi và phần `BEFORE UPDATE` trong [06_triggers.sql](../src/06_triggers.sql). Ca trigger mẫu là sửa một phiếu đã trả thành đang mượn và thấy PostgreSQL từ chối.

**R1–R3 · Kiểm tra bằng cách đọc lại phiếu sau từng bước.** Gửi Uy thứ tự tham số, kiểu dữ liệu, giá trị mặc định, cách nhận mã phiếu và lỗi mong đợi. Để hướng tới mức tốt, chọn thủ tục lập phiếu làm ví dụ xử lý nhiều bước và chứng minh khi lỗi không có dữ liệu dở dang.

| Đối tượng | Ca hợp lệ | Ca vi phạm |
| --- | --- | --- |
| `sp_lap_phieu_muon` | NM01 mượn TB01, nhận mã phiếu | Mượn lại TB01 khi phiếu mở, số phiếu không tăng |
| `sp_gia_han_phieu` | Hạn 15/12 cộng 3 ngày thành 18/12 | Gia hạn phiếu đã trả, hạn cũ giữ nguyên |
| `sp_tra_thiet_bi` | Ghi ngày trả, thiết bị có thể được mượn tiếp | Trả lại cùng phiếu, ngày trả đầu tiên giữ nguyên |
| `trg_bao_ve_phieu_muon` | Cập nhật hạn hợp lệ trên phiếu mở | Sửa trực tiếp để biến phiếu đã trả thành chưa trả, thao tác bị hủy |

Thử thêm một lần trả hai phiếu đang mở của hai máy khác nhau. Nhờ Hậu chuẩn bị thêm một máy đang hoạt động vì TB02 đã ngừng sử dụng. Khi vấn đáp, chỉ ra điều kiện so sánh dòng cũ và dòng mới.

### Trang – Đọc phiếu và trả lời câu hỏi nghiệp vụ

- [ ] Mở trước. [03_queries_views.sql](../src/03_queries_views.sql) và [05_functions.sql](../src/05_functions.sql). Nhận lược đồ từ Hậu. Bắt đầu bằng một `JOIN` để thấy tên người, thiết bị và hạn trả trên một dòng.
- [ ] Ba hàm để làm lần lượt. Tính số ngày quá hạn của một phiếu, lấy danh sách phiếu quá hạn, rồi đếm lượt mượn theo nhóm thiết bị. Với ví dụ PM01, đối chiếu kết quả 2 ngày và xem phiếu có trong danh sách khi vẫn chưa trả.
- [ ] Truy vấn và khung nhìn. Viết đủ 6 truy vấn theo nhóm cú pháp trong đề. Ví dụ đếm lượt mượn theo nhóm, tìm thiết bị rảnh, tra phiếu quá hạn. Tạo view danh sách phiếu và materialized view tổng hợp lượt mượn. Sau một lượt mượn mới, thử `REFRESH` rồi kiểm tra số liệu.
- [ ] Gửi Uy và Tú. Hai file, lệnh `SELECT` mẫu cho từng hàm, kết quả đã đối chiếu bằng tay và ca vi phạm. Giải thích được vì sao một hàm đọc bảng có cách khai báo khác hàm chỉ tính từ đầu vào.

**Đề xuất sáu câu hỏi cho tệp 03.** Có thể thay câu hỏi nếu vẫn bao phủ nhóm cú pháp trong đề.

| Câu hỏi | Cách làm gợi ý |
| --- | --- |
| Ai mượn máy nào, hạn ngày nào? | JOIN người mượn, phiếu và máy |
| Máy nào đang hoạt động và không có phiếu mở? | Truy vấn lồng với NOT EXISTS |
| Nhóm máy nào có ít nhất hai lượt mượn? | GROUP BY và HAVING |
| Máy nào từng được mượn nhưng hiện không có người giữ? | EXCEPT giữa tập máy từng mượn và tập máy đang mượn |
| Những phiếu nào chưa trả và đã trễ hạn? | CTE lấy phiếu mở rồi lọc theo ngày |
| Mỗi người đang giữ bao nhiêu máy, kể cả người giữ 0 máy? | LEFT JOIN và đếm mã phiếu mở |

**Ba hàm cần kiểm tra.** Các ca đầu vào sai bên dưới là gợi ý. Chốt tham số và hành vi với Uy trước khi viết kiểm thử.

| Đối tượng | Ca hợp lệ | Ca vi phạm đề xuất |
| --- | --- | --- |
| `fn_so_ngay_qua_han` | Hạn 15/12, kiểm tra 17/12 khi chưa trả, được 2 ngày | Thiếu hạn trả bắt buộc |
| `fn_ds_phieu_qua_han` | Danh sách ngày 17/12 có PM01 chưa gia hạn | Thiếu ngày đối chiếu nếu hàm yêu cầu ngày này |
| `fn_thong_ke_nhom_thiet_bi` | Đếm tay số phiếu từng nhóm rồi so với kết quả | Nếu nhận khoảng ngày, thử ngày đầu lớn hơn ngày cuối |

Nếu hàm không nhận các tham số trên, thay bằng ca vi phạm đúng với thiết kế thật. Một danh sách rỗng hợp lệ chưa chứng minh hàm xử lý đầu vào sai. Để hướng tới mức tốt, có thể dùng hàm thống kê kết hợp nhiều bảng và tổng hợp làm hàm phức tạp. Khi vấn đáp, giải thích vì sao phải làm mới kết quả thống kê đã lưu.

### Uy – Ghi nhật ký và giúp nhóm chạy lại các ca thử

- [ ] Mở trước. Phần `evt_ghi_nhat_ky_ddl` và `trg_nhat_ky_xoa_phieu` trong [06_triggers.sql](../src/06_triggers.sql). Chuẩn bị câu lệnh thử ngay. Khi Hậu gửi tên và kiểu cột nhật ký, nối hàm ghi log vào bảng thật.
- [ ] Thử nhật ký DDL. Thêm một cột vào bảng thử. Mở `ddl_audit_log` và chỉ ra dòng ghi ai chạy, lệnh gì và đối tượng nào. Sau đó mở rộng thành ít nhất 10 lệnh `CREATE`, `ALTER`, `DROP` theo đề.
- [ ] Thử xóa phiếu. Trên dữ liệu thử, xóa phiếu đã trả và kiểm tra bản chụp trong `loan_deletion_log`. Thử xóa phiếu đang mượn và xác nhận phiếu vẫn còn.
- [ ] Gửi Tú. Hai khối trigger, tệp [07_tests.sql](../src/07_tests.sql) có kết quả nhận từ cả nhóm, mẫu nhật ký và bảng so sánh hai loại trigger. Khi ghép xong, thử phục hồi bản .backup trên CSDL trống.

**R4–R5 · Tách nhật ký xóa phiếu khỏi nhật ký sửa cấu trúc.** Xóa một phiếu thử thì xem `loan_deletion_log`. Thêm cột hay xóa cả bảng thử thì xem `ddl_audit_log`.

| Đối tượng | Ca hợp lệ | Ca vi phạm |
| --- | --- | --- |
| `trg_nhat_ky_xoa_phieu` | Xóa phiếu đã trả, so bản chụp với dòng trước khi xóa | Xóa phiếu còn mở, phải báo lỗi và vẫn đọc được phiếu |
| `evt_ghi_nhat_ky_ddl` | Thêm cột mới, tìm đúng tài khoản, loại lệnh và bảng trong nhật ký | Thêm lại cùng tên cột để tạo lỗi, kiểm tra không có bản ghi thành công mới cho lần lỗi |

Đánh số 4 lệnh tạo bảng thử là D01–D04, 4 lệnh sửa là D05–D08, 2 lệnh xóa trong giờ là D09–D10. Với từng mã lưu lệnh, thời điểm, đối tượng, pha và các dòng nhật ký tương ứng. Ghi ca bị chặn riêng. Khi vấn đáp, giải thích vì sao 10 dòng nhật ký chưa chắc tương ứng 10 lệnh.

## 4. Bàn giao theo tệp trong src/

| Tệp nộp trong src/ | Người phụ trách và điểm bàn giao |
| --- | --- |
| [01_schema.sql](../src/01_schema.sql), [02_data.sql](../src/02_data.sql) | Hậu viết. Dựng schema, tạo ràng buộc và sinh dữ liệu. Tú, Uy duyệt định nghĩa bảng bảo trì và bảng nhật ký. |
| [03_queries_views.sql](../src/03_queries_views.sql) | Trang viết. Có 6 truy vấn bao phủ `JOIN`, truy vấn lồng, `GROUP` BY/HAVING, phép toán tập hợp và `CTE`. Tạo 1 view thường và 1 materialized view. |
| [04_procedures.sql](../src/04_procedures.sql) | Toàn viết. Cài 3 thủ tục. Chạy từng `CALL` trên một phiếu trước. Thử trả hai mã phiếu để hiểu vòng `FOREACH`, rồi rà IF và xử lý lỗi theo đề. |
| [05_functions.sql](../src/05_functions.sql) | Trang viết. Cài 3 hàm nghiệp vụ, gồm hàm vô hướng, hàm trả bảng và hàm thống kê. Chọn và giải thích `IMMUTABLE`, `STABLE` hoặc `VOLATILE` cho từng hàm. |
| [06_triggers.sql](../src/06_triggers.sql) | Tú ghép phần của Hậu, Toàn, Uy và mình. Cài các hàm trigger và 3 trigger bảng trước, sau đó cài 2 event trigger. |
| [07_tests.sql](../src/07_tests.sql), [README.md](../src/README.md) | Uy ghép ca thử của cả nhóm. Tú hướng dẫn cách cài, chạy, sao lưu, phục hồi và demo trên PostgreSQL 18. |

Thứ tự. Chạy 01 → 02 → 03 → 04 → 05 → 06 → 07 trên CSDL trống. View ở tệp 03 đọc trực tiếp bảng. Thủ tục, hàm và view thống nhất cột nguồn ở tệp 01. Ca vi phạm bắt đúng lỗi dự kiến để bộ test vẫn chạy hết; trường hợp sai kỳ vọng phải báo thất bại.

## 5. Kiểm tra chéo và xác nhận

Mỗi người nộp mã có chú thích tác giả, ca kiểm thử và đoạn báo cáo cho phần mình. Tú và Uy kiểm tra chéo phần DDL. Hậu và Toàn kiểm tra chéo quy tắc mượn–trả. Trang đối chiếu số liệu báo cáo với dữ liệu của Hậu.

Khi gửi bàn giao. Gửi phần mã, một lệnh mẫu để người khác chạy lại, kết quả thực tế của ca hợp lệ và ca vi phạm, cùng đoạn báo cáo của phần mình. Dùng mẫu trong [README.md](../src/README.md).

Quy ước bàn giao. Đặt `-- Tac gia: <họ tên>` ngay trên `CREATE` theo yêu cầu đề. Mỗi người cập nhật nhật ký nhóm tối thiểu mỗi tuần. Tú duyệt thay đổi trước khi ghép và xuất lịch sử commit kèm hồ sơ.

| Mã ca | Người viết | Đối tượng và quy tắc | Lệnh SQL | Kỳ vọng | Thực tế | Kết luận |
| --- | --- | --- | --- | --- | --- | --- |
| Ví dụ R6-01 | Tú | `evt_chan_drop_table`, R6 ngoài giờ | `DROP TABLE drop_test_table;` | Báo lỗi, bảng và dữ liệu còn nguyên khi kiểm tra lại | Chưa chạy | Chờ kiểm thử |

Ghi thêm câu `SELECT` kiểm tra dữ liệu và kết quả trả về sau khi thử. Mỗi người gửi Uy ít nhất một ca hợp lệ và một ca vi phạm cho từng thủ tục, hàm hoặc trigger mình viết.

## 6. Phân vai khi báo cáo

| Thời lượng | Người trình bày và nội dung |
| --- | --- |
| 10 phút trình bày | Tú mở bài và giải thích quy tắc bảo trì. Hậu trình bày ERD. Toàn trình bày luồng mượn–trả và xử lý lỗi. Trang trình bày truy vấn, view và hàm. Uy so sánh event trigger với trigger bảng. |
| 5 phút demo | Toàn chạy `CALL` lập phiếu hoặc xử lý một ca lỗi. Trang mở kết quả nghiệp vụ. Tú chạy `DROP TABLE` ngoài giờ và trong giờ trên bảng thử. Uy mở nhật ký DDL và đối chiếu kết quả. |
| 5 phút vấn đáp | Mỗi người chuẩn bị giải thích và sửa một điều kiện trong đối tượng mình đứng tên. Hậu chuẩn bị phần ràng buộc và trigger cấp thiết bị. |
