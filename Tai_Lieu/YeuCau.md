# DT24 – Yêu cầu đề bài và tiêu chí chấm điểm

**Hệ quản trị CSDL (31241283) · Chương 7 · CLO4 và CLO3**

Nguồn đối chiếu là [HQTCSDL.pdf](HQTCSDL.pdf). Đây là bản diễn giải các phần áp dụng cho DT24. Các ô bên dưới dùng để nhóm tự đánh dấu sau khi có minh chứng. Xem [kế hoạch triển khai](KeHoach.md) và [phân công từng người](PhanCong.md).

## 1. Câu hỏi nhóm phải trả lời

Theo [trang 10, dòng DT24](HQTCSDL.pdf#page=10), làm thế nào để ghi nhận các lệnh thay đổi cấu trúc (DDL) trong một cơ sở dữ liệu và chặn `DROP TABLE` ngoài khung giờ bảo trì?

- [ ] Chọn một bài toán có ít nhất 6 bảng.
- [ ] Tạo event trigger tại `ddl_command_end`, lấy thông tin qua `pg_event_trigger_ddl_commands()` để ghi nhật ký DDL.
- [ ] Tạo event trigger dùng `sql_drop` hoặc `ddl_command_start` để chặn xóa bảng theo điều kiện thời gian.
- [ ] Trình bày nhật ký sau ít nhất **10 lệnh** bao gồm cả `CREATE`, `ALTER` và `DROP`. Đếm số lệnh, vì một lệnh có thể sinh nhiều dòng nhật ký.
- [ ] Trình diễn thêm một ca `DROP TABLE` bị chặn. Giữ bằng chứng để trình bày.
- [ ] Nộp bảng so sánh event trigger và trigger trên bảng.

**Phân biệt yêu cầu và phương án nhóm chọn**

| Đề quy định | Nhóm dự kiến thực hiện |
| --- | --- |
| Tự chọn nghiệp vụ, tối thiểu 6 bảng | Đăng ký học phần sinh viên với 7 bảng |
| Chặn xóa ngoài giờ bảo trì | Dùng `sql_drop` và bảng lưu giờ bảo trì. Khoảng 22 giờ đến trước 23 giờ chỉ là ví dụ |
| Tối thiểu 10 lệnh DDL và minh chứng chặn xóa | 4 lệnh tạo, 4 lệnh sửa, 2 lệnh xóa thành công trên bảng thử. Thử riêng ca bị chặn và đọc lại dữ liệu |
| Demo trực tiếp | Dùng psql trên PostgreSQL 18. Đề cho phép demo trực tiếp trên PostgreSQL, không bắt buộc làm website |

## 2. Phần kỹ thuật chung vẫn phải làm

Theo [trang 1–2](HQTCSDL.pdf#page=1), có thể dùng lại đối tượng của phần lõi để đáp ứng trọng tâm nếu phù hợp. Nhóm cần đáp ứng đủ các thao tác và loại đối tượng dưới đây.

| Hạng mục | Mức tối thiểu | Đối chiếu với tệp dự kiến |
| --- | --- | --- |
| Lược đồ và dữ liệu (CLO1) | ≥ 6 bảng, có khóa chính, khóa ngoại, `NOT NULL`, `CHECK`. Bảng danh mục ≥ 20 dòng, bảng giao dịch ≥ 200 dòng | 01–02. Nhóm dùng 50 sinh viên, 20 học phần, 40 lớp và 200 lượt đăng ký |
| Truy vấn (CLO1) | ≥ 6 truy vấn nghiệp vụ, bao phủ `JOIN`, truy vấn lồng, `GROUP BY/HAVING`, phép toán tập hợp và CTE | 03. Ghi câu hỏi nghiệp vụ bên trên từng truy vấn |
| Khung nhìn (CLO1) | ≥ 2 khung nhìn, trong đó có 1 materialized view | 03. Nhóm chọn 1 view thường và 1 materialized view |
| Thủ tục (CLO2) | ≥ 3 procedure gọi bằng `CALL`. Có `IN` và `INOUT` hoặc `OUT`, ít nhất 1 tham số mặc định, biến cục bộ, `IF`, vòng lặp, `RAISE EXCEPTION` và khối `EXCEPTION` | 04. Đăng ký, chuyển lớp, hủy đăng ký |
| Hàm (CLO3) | ≥ 3 hàm ngoài hàm trigger. Có hàm trả một giá trị và hàm trả bảng bằng `RETURNS TABLE` hoặc `SETOF`. Khai báo đúng `IMMUTABLE`, `STABLE` hoặc `VOLATILE` | 05. Tổng tín chỉ, số chỗ trống và thống kê theo học phần |
| Trigger (CLO4) | ≥ 3 trigger bao phủ `INSERT`, `UPDATE`, `DELETE` và cả `BEFORE`, `AFTER`. Ít nhất 1 trigger dùng `OLD`/`NEW` để chặn vi phạm | 06. Nhóm bố trí 3 trigger bảng và 2 event trigger của DT24 |
| Kiểm thử (CLO2–4) | Mỗi thủ tục, hàm, trigger có ≥ 2 ca gồm 1 hợp lệ và 1 vi phạm. Ghi câu lệnh, kỳ vọng, kết quả thực tế | 07. Tổng hợp theo từng đối tượng đứng tên |
| Sao lưu (CLO1) | Tạo tệp sao lưu bằng `pg_dump -Fc` và phục hồi được vào CSDL trống bằng `pg_restore` | README và `backup/course_registration.backup`. Kết quả chạy 07 sau phục hồi ghi trong `backup/KetQua_DangKyHocPhan.txt` |

Với phương án nhóm chọn, 3 thủ tục + 3 hàm nghiệp vụ + 3 trigger bảng + 2 event trigger = **11 đối tượng cần theo dõi, ít nhất 22 lượt kiểm thử theo đối tượng**. Đây là cách nhóm tính khối lượng. Một kịch bản có thể kiểm tra nhiều đối tượng nếu ghi rõ kết quả từng phần. Vẫn phải đối chiếu đủ 10 lệnh DDL và ca bị chặn.

## 3. Báo cáo viết

Theo [trang 13](HQTCSDL.pdf#page=13), dùng khổ A4, Times New Roman 13, dài **20–35 trang chưa kể phụ lục**. Chỉ trích đoạn mã chính trong thân bài.

1. **Bìa và bảng phân công.** Mã đề, tên đề, danh sách thành viên và phân công có xác nhận.
2. **Phân tích bài toán.** Mô tả nghiệp vụ, đánh số quy tắc R1, R2…
3. **Thiết kế CSDL.** Sơ đồ ERD, lược đồ quan hệ và các ràng buộc toàn vẹn.
4. **Cài đặt.** Truy vấn và khung nhìn, thủ tục, hàm, trigger. Mỗi đối tượng có mục đích, quy tắc liên quan, mã chính và bảng kiểm thử.
5. **Trọng tâm DT24.** Dùng lập luận, số liệu hoặc đối chiếu để trả lời câu hỏi mục 1. Đưa vào nhật ký, ca bị chặn và bảng so sánh.
6. **Kết luận.** Kết quả đạt được, hạn chế và hướng mở rộng.
7. **Tài liệu tham khảo và phụ lục.** Ghi rõ mục tài liệu PostgreSQL 18 đã dùng, đính kèm toàn bộ mã nguồn.

## 4. Trách nhiệm cá nhân và thuyết trình

Theo [trang 2](HQTCSDL.pdf#page=2) và [trang 14](HQTCSDL.pdf#page=14):

- [ ] Mỗi người là tác giả chính của ít nhất một thủ tục, hàm hoặc trigger. Đặt `-- Tac gia: <họ tên>` ngay trên lệnh `CREATE` của từng đối tượng.
- [ ] Bảng phân công ghi họ tên, MSSV, phần việc, đối tượng, mục báo cáo và tỷ lệ đóng góp do nhóm thống nhất. Cả nhóm xác nhận.
- [ ] Mỗi tuần ghi nhật ký ít nhất một lần, gồm ngày, nội dung và người thực hiện. Nếu dùng Git, nộp kèm lịch sử commit.
- [ ] Tất cả thành viên đều trình bày một phần. Chuẩn bị 10 phút trình bày, 5 phút demo trực tiếp trên PostgreSQL 18 hoặc chương trình hoàn chỉnh và 5 phút vấn đáp.
- [ ] Mỗi người chuẩn bị trả lời ít nhất một câu về mã mình viết, ví dụ giải thích một dòng hoặc sửa nhanh điều kiện.

## 5. Gói nộp cuối kỳ

Theo [trang 13–14](HQTCSDL.pdf#page=13), nộp **NhomXX_DT24.zip** trên itedu.com.vn vào ngày thi cuối kỳ sau khi báo cáo. Thay XX bằng số nhóm chính thức.

- [ ] Báo cáo PDF.
- [ ] Thư mục `src/` chứa đủ các tệp bên dưới. Làm theo README trên CSDL trống phải chạy tuần tự không lỗi.
- [ ] Tệp `.backup` đã thử phục hồi.
- [ ] Slide và nhật ký làm việc nhóm.
- [ ] Lịch sử commit nếu dùng Git.

```text
src/
├── 01_schema.sql
├── 02_data.sql
├── 03_queries_views.sql
├── 04_procedures.sql
├── 05_functions.sql
├── 06_triggers.sql
├── 07_tests.sql
└── README.md
```

**Cần xác nhận với giảng viên.** Trang 1 đặt quy mô 5–7 người, môi trường PostgreSQL 18 với pgAdmin 4 hoặc psql, SQL và PL/pgSQL, lịch thi, kênh nộp và thời lượng 20 phút trong phần giả định. Các phần sau nêu cụ thể môi trường, hồ sơ và thời lượng như trên. Đối chiếu thông báo của lớp để chốt ngày thi, số nhóm và mọi điều chỉnh.

## 6. Tự đánh giá theo thang điểm

Bảng dưới tóm tắt mức tốt của [rubric trang 14–16](HQTCSDL.pdf#page=14). Mức tốt từ 80% điểm tiêu chí, mức đạt từ 50% đến 79%, chưa đạt dưới 50%.

| Tiêu chí | Điểm tối đa | Muốn đạt mức tốt cần chứng minh |
| --- | ---: | --- |
| 1. Thiết kế, truy vấn và khung nhìn | 1,5 | Ràng buộc đúng nghiệp vụ, truy vấn và khung nhìn trả kết quả đúng |
| 2. Thủ tục | 1,5 | Ít nhất 3 thủ tục chạy đúng, có ít nhất 1 thủ tục phức tạp với nhiều bước, xử lý lỗi và bảo đảm toàn vẹn giao dịch |
| 3. Hàm | 1,5 | Ít nhất 3 hàm đúng, có hàm trả bảng và ít nhất 1 hàm phức tạp. Giải thích được lựa chọn mức biến động của hàm |
| 4. Trigger | 1,5 | Đủ sự kiện và thời điểm, chặn đúng vi phạm bằng OLD/NEW, không lặp vô hạn |
| 5. Trọng tâm DT24 | 1,5 | Trả lời đúng câu hỏi, đủ minh chứng và người khác có thể làm lại |
| 6. Kiểm thử và khả năng tái lập | 0,5 | Chạy tuần tự, phục hồi thành công, đủ ca thử cho từng đối tượng |
| 7. Báo cáo và trình bày | 1,0 | Đúng cấu trúc, nhất quán thuật ngữ, có nguồn, demo thành công và đúng giờ |
| 8. Đóng góp và vấn đáp cá nhân | 1,0 | Có ghi nhận tác giả, giải thích và sửa được mã mình viết |

**Điểm cá nhân = tổng điểm nhóm ở tiêu chí 1–7 (tối đa 9) × hệ số đóng góp + điểm tiêu chí 8 (tối đa 1).**

Trang 16 đề xuất hệ số mặc định 1,0 và có thể giảm còn 0,5–0,8 nếu minh chứng cho thấy đóng góp ít hơn rõ rệt. Nếu không giải thích được bất kỳ phần mã hoặc cấu hình nào mình nhận là tác giả, hoặc tỷ lệ đóng góp dưới 10%, điểm cá nhân bị giới hạn tối đa 5,0. Tỷ lệ đóng góp trong bảng phân công và hệ số nhân điểm là hai đại lượng khác nhau.
