# DT24 – Event trigger kiểm soát thay đổi cấu trúc

Nhóm xây dựng CSDL quản lý mượn–trả thiết bị phòng thực hành bằng PostgreSQL 18, SQL và PL/pgSQL. Mỗi phiếu ghi một người và một thiết bị. Nhóm học qua ba thao tác trên cùng phiếu: lập phiếu, gia hạn và trả thiết bị. Phần trọng tâm ghi nhật ký `CREATE`, `ALTER`, `DROP` và chặn `DROP TABLE` ngoài giờ bảo trì.

[Tổng quan dự án](../README.md) · [Yêu cầu](../Tai_Lieu/YeuCau.md) · [Kế hoạch](../Tai_Lieu/KeHoach.md) · [Phân công](../Tai_Lieu/PhanCong.md)

> **Trạng thái tích hợp 25/12/2026** — Đã ghép phần Hậu, Trang, Uy và Tú. Còn chờ Toàn bàn giao 3 thủ tục, trigger bảo vệ phiếu khi cập nhật và các ca kiểm thử tương ứng. Bộ kiểm thử đang có 25 ca, chưa bao gồm phần Toàn. Chạy bằng psql vì tệp 07 dùng lệnh riêng của psql. Dùng CSDL thực hành trống và tài khoản có quyền tạo event trigger.

**Trước khi sửa SQL**, chuyển sang nhánh cá nhân theo [quy định Git của nhóm](../README.md#làm-việc-chung-trên-github). Chỉ push lên nhánh của mình và mở Pull Request vào `main`.

## Việc đầu tiên của từng người

Sau khi nạp dữ liệu mẫu, NM01 đang giữ TB01 theo phiếu 196. Dùng TB01 cho ca mượn trùng, TB02 cho máy ngừng sử dụng, TB03 cho máy bảo trì và TB08 cho ca hợp lệ. Kiểm tra trước buổi demo vì trạng thái có thể thay đổi sau mỗi lần chạy.

```sql
SET TIME ZONE 'Asia/Ho_Chi_Minh';
SELECT e.ma_thiet_bi, e.tinh_trang, l.ma_phieu, l.ma_nguoi_muon,
       (e.tinh_trang = 'dang_su_dung' AND l.ma_phieu IS NULL) AS co_the_muon
FROM equipment e
LEFT JOIN loans l ON l.ma_thiet_bi = e.ma_thiet_bi AND l.thoi_diem_tra IS NULL
WHERE e.ma_thiet_bi IN ('TB01', 'TB02', 'TB03', 'TB08')
ORDER BY e.ma_thiet_bi;
```

Q5 và hàm danh sách quá hạn tính theo ngày của phiên làm việc. Phiếu đến hạn hôm nay vẫn đúng hạn, sang ngày mai mới trễ một ngày nếu chưa trả.

| Thành viên | Mở file và làm việc nhỏ đầu tiên | Kết quả gửi cho ai |
| --- | --- | --- |
| **Hậu** | Mở [01_schema.sql](01_schema.sql) và [02_data.sql](02_data.sql). Tạo các bảng nghiệp vụ và dữ liệu nhỏ gồm 1 người, 1 nhóm và 2 thiết bị. Chạy một truy vấn cho thấy phiếu nối đúng người và thiết bị. | Gửi cả nhóm tên cột, kiểu dữ liệu, khóa và mã mẫu. Sau đó hoàn thiện 7 bảng, dữ liệu đủ số lượng và trigger kiểm tra thiết bị. |
| **Toàn** | Mở [04_procedures.sql](04_procedures.sql). Nhận lược đồ từ Hậu và viết `CALL` lập một phiếu trước. Truy vấn `loans` để thấy phiếu mới. | Gửi Uy lệnh ví dụ và lỗi mong đợi. Làm tiếp gia hạn, trả và trigger chặn sửa phiếu sai quy tắc. |
| **Trang** | Mở [03_queries_views.sql](03_queries_views.sql). Nhận lược đồ từ Hậu và dùng một `JOIN` để hiện người mượn, thiết bị và hạn trả. Sau đó viết hàm tính số ngày quá hạn trong [05_functions.sql](05_functions.sql). | Gửi Uy lệnh `SELECT` mẫu và kết quả đối chiếu. Ví dụ phiếu hạn 15/12, chưa trả đến 17/12 thì quá hạn 2 ngày. |
| **Uy** | Mở phần ghi nhật ký DDL trong [06_triggers.sql](06_triggers.sql). Chuẩn bị một lệnh thêm cột vào bảng thử. Khi có bảng nhật ký, chạy và chỉ ra dòng ghi đúng lệnh. | Gửi Tú dòng nhật ký và lệnh tạo ra nó. Làm thêm trigger xóa phiếu, rồi tổng hợp ca thử của cả nhóm vào tệp 07. |
| **Tú** | Mở phần chặn xóa trong [06_triggers.sql](06_triggers.sql). Thử cùng lệnh `DROP TABLE` ngoài giờ và trong giờ trên `drop_table_lab`. Phần thử này có thể làm song song với Hậu. | Gửi Uy lỗi cùng kết quả xác nhận bảng còn dữ liệu, rồi kết quả xóa thành công. Sau khi nhận mã của nhóm, ghép và chạy bộ `01`–`07`. |

Trong buổi làm chung đầu tiên, mỗi người chạy một việc nhỏ và giải thích kết quả bằng lời của mình. Xem **trang 4–5 của kế hoạch Word** để biết từng bước và các phần cần hoàn thiện sau bài thử.

## Tên database và tên bảng

| Database | Dùng để làm gì |
| --- | --- |
| `equipment_loans` | Database bài chính, nơi cả nhóm ghép nghiệp vụ mượn–trả và hai event trigger. |
| `drop_table_lab` | Database thử của Tú, dùng hai bảng `maintenance_windows` và `drop_test_table` để thực hành chặn xóa bảng. |
| `equipment_loans_restore` | Database trống để Uy kiểm tra phục hồi từ tệp sao lưu. |

| Bảng trong `equipment_loans` | Lưu gì |
| --- | --- |
| `borrowers` | Người mượn. |
| `equipment_categories` | Nhóm thiết bị, ví dụ máy chiếu, micro và dây cáp. |
| `equipment` | Từng thiết bị vật lý và tình trạng sử dụng. |
| `loans` | Mỗi phiếu gắn một người và một thiết bị, có thời điểm mượn, hạn trả và thời điểm trả. |
| `maintenance_windows` | Khoảng thời gian cho phép chạy `DROP TABLE`. |
| `ddl_audit_log` | Nhật ký thay đổi cấu trúc, gồm người chạy, thời điểm, lệnh và đối tượng khi có. |
| `loan_deletion_log` | Bản chụp dữ liệu của phiếu mượn đã xóa. |

Dùng các tên bảng đã chốt trong lược đồ, truy vấn, thủ tục, hàm và kiểm thử. Hậu chốt tên cột, kiểu dữ liệu và khóa rồi gửi cả nhóm. `drop_test_table` là bảng thực hành, ngoài 7 bảng của bài chính.

## Tệp và người phụ trách

| Tệp | Phụ trách | Bàn giao |
| --- | --- | --- |
| [01_schema.sql](01_schema.sql) | Hậu. Tú và Uy duyệt hai bảng quản trị. | ERD, bảng/cột/khóa, ràng buộc và chỉ mục theo quy tắc mượn–trả. |
| [02_data.sql](02_data.sql) | Hậu | Tối thiểu 20 thiết bị, 200 phiếu và mã bản ghi mẫu để cả nhóm đối chiếu. |
| [03_queries_views.sql](03_queries_views.sql) | Trang | Ít nhất 6 truy vấn, 1 view thường và 1 materialized view. Kèm ví dụ refresh và kết quả đối chiếu. |
| [04_procedures.sql](04_procedures.sql) | Toàn | 3 thủ tục lập phiếu, gia hạn, trả thiết bị và chữ ký `CALL`, kèm ca hợp lệ và ca vi phạm. |
| [05_functions.sql](05_functions.sql) | Trang | 3 hàm nghiệp vụ, có hàm vô hướng và hàm trả bảng. Kèm ví dụ gọi và kiểm thử. |
| [06_triggers.sql](06_triggers.sql) | Tú tích hợp. Hậu làm `BEFORE INSERT`, Toàn làm `BEFORE UPDATE`, Uy làm `AFTER DELETE` và `ddl_command_end`, Tú làm `sql_drop`. | 3 trigger nghiệp vụ và 2 event trigger, kèm ca kiểm thử cho mỗi đối tượng. |
| [07_tests.sql](07_tests.sql) | Uy tổng hợp. Từng người cung cấp ca thử cho phần mình. | Ca kiểm thử chạy lại được, nhật ký ≥ 10 lệnh DDL thành công và chứng cứ `DROP TABLE` bị chặn ngoài giờ. |
| [README.md](README.md) | Tú | Cập nhật hướng dẫn cài đặt, chạy, phục hồi và demo theo bản tích hợp. |

## Chạy thử và giải thích trước khi mở rộng

- **Mượn–trả.** Tạo 1 người và 2 thiết bị. Lập phiếu mượn 1 thiết bị, thử mượn lại để thấy bị từ chối, rồi gia hạn và trả. Quan sát đúng một dòng trong bảng `loans`.
- **Kiểm soát DDL.** Trên bảng thử, chạy `CREATE TABLE` hoặc `ALTER TABLE` rồi mở nhật ký. Thử `DROP TABLE` ngoài giờ để thấy lỗi và kiểm tra bảng còn tồn tại. Sau đó thử lại trong giờ.
- **Hoàn thiện phần nộp.** Mở rộng dữ liệu và số ca theo đề sau khi cả nhóm giải thích được hai luồng trên. Mỗi người tự chạy và giải thích ít nhất một ca hợp lệ và một ca vi phạm cho đối tượng mình viết.

## Thứ tự bắt đầu

1. **Hậu** bàn giao bảng, cột, khóa và mã dữ liệu mẫu. **Tú và Uy** chốt cột của `maintenance_windows` và `ddl_audit_log`, rồi thử hai event trigger bằng bảng thử.
2. **Toàn** gửi chữ ký `CALL` và lỗi dự kiến. **Trang** gửi chữ ký hàm, định nghĩa view và câu hỏi cho từng truy vấn. Cả hai có thể viết song song sau khi chốt hợp đồng dữ liệu với Hậu.
3. **Mỗi tác giả** đặt `-- Tac gia: <họ tên>` ngay trên lệnh `CREATE` của thủ tục, hàm hoặc trigger. Gửi Uy tối thiểu một ca hợp lệ và một ca vi phạm cho mỗi đối tượng, kèm lệnh, kỳ vọng và kết quả thực tế.
4. **Tú** ghép tệp 06 và **Uy** ghép tệp 07. Nhóm chạy từ CSDL trống trước khi thu minh chứng.

### Thông tin cần có trước khi ghép mã

| Ai gửi cho ai | Gửi gì để người nhận dùng được |
| --- | --- |
| **Hậu → cả nhóm** | Tên bảng, tên cột, kiểu dữ liệu, khóa và một ví dụ dữ liệu. Chỉ rõ cột nào cho biết phiếu đã trả và mã mẫu nào là thiết bị rảnh, đang mượn hoặc ngừng sử dụng. |
| **Toàn, Trang → Uy** | Tên đối tượng, thứ tự và kiểu tham số, giá trị mặc định hoặc kiểu kết quả nếu có. Kèm một lệnh `CALL` hoặc `SELECT` có thể chép chạy, kết quả mong đợi và mã lỗi PostgreSQL (`SQLSTATE`) nếu ca phải báo lỗi. |
| **Hậu, Tú, Uy → nhau** | Chốt tên và kiểu cột của `maintenance_windows` và `ddl_audit_log`. Ghi rõ pha do mỗi event trigger ghi. Thống nhất cách đối chiếu từng câu DDL với nhật ký và dùng thông báo lỗi cùng truy vấn xác nhận cho ca `DROP TABLE` bị chặn. |

### Mẫu bàn giao của một thành viên

Gửi **tệp hoặc phần mã đã thay đổi**, **cách chạy**, **ca thử có kết quả thực tế** và **đoạn báo cáo của phần mình**. Nếu làm tệp 06 dùng chung, chỉ rõ khối trigger và hàm xử lý của mình để Tú ghép. Mỗi ca nên đủ thông tin cho người khác chạy lại, ví dụ:

| Mã ca và đối tượng | Chuẩn bị và câu lệnh | Kỳ vọng | Thực tế |
| --- | --- | --- | --- |
| DDL-R6-01 · `evt_chan_drop_table` · Tú | Dùng `drop_test_table` có 1 dòng, chạy ngoài mọi cửa sổ bảo trì. Trong phiên psql tự xác nhận từng lệnh, chạy `DROP TABLE` rồi chạy `SELECT count(*)` trên bảng thử. | Lệnh xóa báo đúng lỗi quy tắc bảo trì. Truy vấn còn 1 dòng. | Điền lỗi và số dòng sau khi chạy thật. |

Người nhận chạy lại ít nhất một ca dựa trên thông tin được gửi. Tú và Uy xem chéo phần DDL. Hậu và Toàn xem chéo phần mượn–trả. Trang đối chiếu số liệu với dữ liệu mẫu của Hậu. Uy ghi kết quả vào tệp 07 và Tú kiểm tra bộ `01`–`07` khi ghép.

## Chạy bản tích hợp trên CSDL trống

Cần có PostgreSQL 18, bộ lệnh `psql`, `createdb`, `pg_dump`, `pg_restore` và một tài khoản trên máy chủ thực hành có quyền tạo CSDL và event trigger. Các lệnh dùng kết nối PostgreSQL đã cấu hình trên máy qua `PGHOST`, `PGPORT` và `PGUSER` nếu cần. Chạy từ thư mục `HQTCSDL` để dựng và kiểm thử bài chính trên CSDL trống.

```sh
createdb equipment_loans &&
psql -X -v ON_ERROR_STOP=1 -d equipment_loans \
  -c "SET TIME ZONE 'Asia/Ho_Chi_Minh'" \
  -f src/01_schema.sql \
  -f src/02_data.sql \
  -f src/03_queries_views.sql \
  -f src/04_procedures.sql \
  -f src/05_functions.sql \
  -f src/06_triggers.sql \
  -f src/07_tests.sql
```

Khi tích hợp lại, chạy vào một CSDL trống với tên mới. Tệp 07 cần bắt đúng lỗi dự kiến của ca vi phạm để tiếp tục các ca sau. Nếu sai kỳ vọng, bộ kiểm thử phải trả lỗi.

### Kiểm tra sao lưu và phục hồi

```sh
pg_dump -Fc -d equipment_loans -f equipment_loans.backup &&
createdb equipment_loans_restore &&
pg_restore --exit-on-error -d equipment_loans_restore equipment_loans.backup
```

Sau khi phục hồi, đối chiếu số dòng, kiểm tra các đối tượng SQL và demo lại ca `DROP TABLE` bị chặn trên bảng thử. Trích riêng thông báo lỗi và kết quả kiểm tra bảng còn dữ liệu để đưa vào báo cáo.

## Checklist nghiệm thu theo đề

Đối chiếu với đề môn học ở trang 1–2, 10 và 13–16. Đánh dấu từng mục sau khi có kết quả thực tế trên PostgreSQL 18 hoặc có hồ sơ để kiểm tra.

### Phần SQL chung

- [ ] **Hậu – Lược đồ và dữ liệu.** Có ít nhất 6 bảng với PK, FK, `NOT NULL`, `CHECK` phù hợp. Mô hình mỗi phiếu một thiết bị của nhóm có 7 bảng. Kết quả đếm cho thấy ít nhất 20 thiết bị và 200 phiếu mượn.
- [ ] **Trang – Truy vấn và khung nhìn.** Có ít nhất 6 truy vấn nghiệp vụ, bao phủ `JOIN`, truy vấn lồng, `GROUP BY/HAVING`, phép toán tập hợp và CTE. Có ít nhất 2 khung nhìn, trong đó 1 materialized view. Có kết quả đối chiếu với dữ liệu mẫu.
- [ ] **Toàn – Thủ tục.** Có 3 thủ tục chạy bằng `CALL`. Bộ thủ tục thể hiện `IN`, `INOUT` hoặc `OUT`, ít nhất 1 tham số mặc định, biến cục bộ, `IF`, vòng lặp, `RAISE EXCEPTION` và khối `EXCEPTION`. Ca lỗi lập phiếu xác nhận dữ liệu vẫn nhất quán.
- [ ] **Trang – Hàm.** Có 3 hàm nghiệp vụ không tính hàm trigger, gồm ít nhất 1 hàm trả vô hướng và 1 hàm trả bảng (`RETURNS TABLE` hoặc `SETOF`). Giải thích mức `IMMUTABLE`, `STABLE` hoặc `VOLATILE` theo mỗi hàm. Dùng hàm thống kê theo nhóm thiết bị để minh họa phần tổng hợp có nhiều bước.
- [ ] **Hậu, Toàn, Uy – Trigger bảng.** Có 3 trigger bao phủ `INSERT`, `UPDATE`, `DELETE` và cả `BEFORE`, `AFTER`. Có ca chứng minh ít nhất 1 trigger dùng `OLD/NEW` để chặn vi phạm.
- [ ] **Uy – Kiểm thử và sao lưu.** Có ít nhất 1 ca hợp lệ và 1 ca vi phạm cho **từng** thủ tục, hàm và trigger. Ghi câu lệnh, kỳ vọng và kết quả thực tế. Với 3 thủ tục, 3 hàm, 3 trigger bảng và 2 event trigger, nhóm chuẩn bị ít nhất 22 ca đối tượng. Chạy `01`–`07` theo thứ tự trên CSDL trống và kiểm tra phục hồi được tệp `.backup` tạo bằng `pg_dump -Fc`.

### Phần riêng của DT24

- [ ] **Uy – Nhật ký DDL.** Event trigger `ddl_command_end` dùng `pg_event_trigger_ddl_commands()`. Có nhật ký đối chiếu với ít nhất 10 **câu lệnh** thành công, gồm `CREATE`, `ALTER`, `DROP`. Một câu lệnh có thể sinh nhiều dòng nhật ký.
- [ ] **Tú và Uy – Chặn xóa.** Demo `DROP TABLE` ngoài giờ bằng `sql_drop`, giữ thông báo lỗi và kết quả truy vấn chứng minh bảng cùng dữ liệu vẫn còn. Có ca xóa thành công trong giờ bảo trì trên bảng thử.
- [ ] **Tú và Uy – Bảng so sánh.** Đối chiếu event trigger với trigger trên bảng theo phạm vi, sự kiện, thời điểm, thông tin nhận được và một ví dụ thực tế của nhóm.

### Báo cáo và nộp bài

- [ ] **Cả nhóm – Báo cáo.** PDF khổ A4, Times New Roman 13, 20–35 trang chưa kể phụ lục. Đủ 7 mục gồm bìa và bảng phân công, phân tích nghiệp vụ R1…, thiết kế ERD và lược đồ, cài đặt và kiểm thử, nội dung trọng tâm DT24, kết luận, tài liệu tham khảo và phụ lục mã nguồn đầy đủ.
- [ ] **Cả nhóm – Đóng góp cá nhân.** Bảng phân công có họ tên, MSSV, đối tượng phụ trách, mục báo cáo, tỷ lệ đóng góp đã thống nhất và xác nhận của nhóm. Mỗi người là tác giả chính của ít nhất 1 thủ tục, hàm hoặc trigger và ghi tác giả ngay trên `CREATE`. Nhật ký nhóm ghi ít nhất mỗi tuần một lần, có ngày, nội dung và người thực hiện. Nếu dùng Git, nộp kèm lịch sử commit.
- [ ] **Tú – Tổng duyệt và hồ sơ.** Có 10 phút trình bày, 5 phút demo, 5 phút vấn đáp. Cả 5 người đều nói một phần và tự giải thích được đối tượng mình viết. ZIP `NhomXX_DT24.zip` gồm báo cáo PDF, `src/` với đủ 7 tệp SQL và README, tệp `.backup`, slide và nhật ký nhóm. Nộp trên `itedu.com.vn` sau khi báo cáo vào ngày thi theo đề.
