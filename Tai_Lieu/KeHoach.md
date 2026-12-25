# DT24 – Kế hoạch kiểm soát thay đổi cấu trúc bằng event trigger

[Yêu cầu và thang điểm](YeuCau.md) · [Phân công từng người](PhanCong.md) · [Đề bài](HQTCSDL.pdf)

## 1. Dự án dùng để làm gì?

**Phòng thực hành cần biết ai đang giữ máy chiếu, khi nào phải trả và máy nào còn rảnh.** Nhóm xây dựng cơ sở dữ liệu (CSDL) trên PostgreSQL 18 để nhân viên có thể lập phiếu mượn, gia hạn, ghi nhận trả máy và tra cứu các phiếu quá hạn.

**Câu hỏi chính của DT24 là làm sao bảo vệ nơi lưu những phiếu đó.** Nếu một người có quyền quản trị xóa nhầm bảng `loans`, cả lịch sử mượn có thể mất. Nhóm cần ghi lại tài khoản nào đã thay đổi cấu trúc, vào lúc nào, tác động tới đối tượng nào và tự động từ chối lệnh xóa bảng ngoài giờ bảo trì.

Nhóm chọn trình diễn trực tiếp bằng SQL trên PostgreSQL 18. Có thể hoàn thành phần demo này mà không cần xây dựng website. Các tệp trong [src](../src/) hiện là khung có ghi việc cần làm. Những kết quả bên dưới là **kỳ vọng để kiểm thử**, chưa phải kết quả đã chạy.

### Theo dõi một phiếu mượn từ đầu đến cuối

> Ví dụ PM01 bên dưới dùng để giải thích nghiệp vụ. Khi demo với dữ liệu thật của tệp 02, TB01 đã có phiếu mở 196 của NM01. Hãy dùng TB08 cho ca mượn mới.

Giả sử ngày 12/12, người mượn NM01 đến nhận máy chiếu TB01. TB01 còn được phép sử dụng và chưa có ai mượn. TB02 đã ngừng sử dụng.

| Tình huống | Điều phải thấy trong CSDL | Người phụ trách chính |
| --- | --- | --- |
| NM01 mượn TB01 trong 3 ngày | Có một phiếu PM01, hạn 15/12, ngày trả thực tế còn trống | Hậu kiểm tra thiết bị, Toàn lập phiếu |
| Có người muốn mượn tiếp TB01 | Báo máy đang bận. Vẫn chỉ có một phiếu mở của TB01 | Hậu và Toàn |
| Chuyển sang mượn TB02 | Từ chối vì máy đã ngừng sử dụng, dù không ai giữ máy | Hậu |
| Ngày 17/12, PM01 vẫn chưa trả và chưa gia hạn | Danh sách quá hạn có PM01, số ngày trễ là 17 − 15 = 2 | Trang |
| NM01 trả TB01 ngày 17/12 | PM01 vẫn còn, ngày trả là 17/12. TB01 có thể cho mượn tiếp | Toàn |
| Thử xóa một bản sao phiếu đã trả trên dữ liệu thử | Có thể xem lại nội dung cũ trong bảng nhật ký xóa phiếu | Uy |

**Thử riêng việc gia hạn.** Quay lại thời điểm PM01 còn mở và hạn trả là 15/12. Nếu gia hạn thêm 3 ngày thì hạn mới là 18/12. Khi đó, đến 17/12 phiếu chưa quá hạn. Tách hai lần thử để tránh dùng hạn mới nhưng vẫn mong kết quả trễ 2 ngày.

### Vì sao cần hai loại trigger?

Trigger là đoạn xử lý PostgreSQL tự gọi khi xảy ra sự kiện đã định. Người dùng chỉ thực hiện thao tác chính. Ví dụ, lúc thêm phiếu, PostgreSQL tự kiểm tra máy có được phép cho mượn hay không.

| Thao tác | Ví dụ trong bài | Cơ chế dùng để xử lý |
| --- | --- | --- |
| Thay đổi dữ liệu | Lập một phiếu mượn bằng `INSERT` hoặc cập nhật ngày trả bằng `UPDATE`. Các lệnh này tác động lên dòng dữ liệu. | Trigger trên bảng kiểm tra quy tắc mượn–trả. |
| Thay đổi cấu trúc (DDL) | `CREATE TABLE` tạo bảng, `ALTER TABLE` sửa cấu trúc và `DROP TABLE` xóa cả bảng cùng dữ liệu trong bảng. | Event trigger ghi nhật ký và kiểm soát lệnh xóa bảng. |

### Ba yêu cầu riêng của DT24

| Yêu cầu | Nhóm phải cho thấy điều gì |
| --- | --- |
| Ghi nhật ký DDL | Cài event trigger ở `ddl_command_end`. Dùng `pg_event_trigger_ddl_commands()` lấy chi tiết thay đổi. Đối chiếu nhật ký với ít nhất 10 lệnh thuộc các nhóm `CREATE`, `ALTER`, `DROP`. |
| Chặn `DROP TABLE` ngoài giờ | Dùng `sql_drop` hoặc `ddl_command_start`. Bản kế hoạch chọn `sql_drop`. Demo lệnh bị từ chối ngoài giờ và chạy `SELECT` để kiểm tra bảng cùng dữ liệu vẫn còn. |
| So sánh hai loại trigger | Nộp bảng so sánh sự kiện kích hoạt, phạm vi, thông tin sẵn có và một ví dụ chạy được cho mỗi loại. |

### Demo trọng tâm – cùng một lệnh xóa bảng, hai kết quả

Tú chuẩn bị bảng thử `drop_test_table` có một dòng dữ liệu. Uy chuẩn bị nơi xem nhật ký khi tích hợp. Ví dụ dưới đây giả định tài khoản có quyền xóa bảng, khung bảo trì từ 22 giờ đến trước 23 giờ và không có khung khác trùng thời điểm.

| Giờ CSDL | Việc thực hiện trên bảng thử | Cách chứng minh |
| --- | --- | --- |
| 21:30 | Đọc dữ liệu rồi thử xóa bảng | Lỗi phải do quy tắc bảo trì. Đọc lại và đối chiếu đúng dòng ban đầu |
| 22:00 | Thử lại cùng lệnh bằng cùng tài khoản | Bắt đầu khung bảo trì, lệnh được phép chạy. Kiểm tra bảng đã mất và xem nhật ký |
| 23:00 | Tạo lại bảng thử có dữ liệu trước khi thử xóa lần nữa | Đã hết giờ bảo trì, lệnh bị chặn và dữ liệu vẫn còn |

Khi tổng duyệt, đặt khung bảo trì theo giờ hiện tại của CSDL để thử ngay. Chỉ dùng bảng thử. Nếu chưa cài cơ chế chặn thì lệnh xóa có thể thành công ngay lần đầu.

```sql
-- Kiểm tra đúng môi trường và thời điểm trước khi thử
SELECT current_database(), clock_timestamp();
SELECT * FROM maintenance_windows;
SELECT * FROM drop_test_table;
```

Sau khi đối chiếu môi trường, chạy riêng lệnh `DROP TABLE drop_test_table;` trên bảng thử. Dùng câu sau để xem bảng còn tồn tại trong đường dẫn tìm kiếm hiện tại hay không.

```sql
SELECT to_regclass('drop_test_table') AS bang_con_lai;
```

Nếu lệnh bị chặn, đọc lại `SELECT * FROM drop_test_table;` và so với dữ liệu trước đó. Nếu xóa thành công, kết quả tra tên bảng phải là `NULL`. Khi chạy trong một giao dịch đã báo lỗi, cần kết thúc giao dịch lỗi bằng `ROLLBACK` trước khi truy vấn lại. Chuẩn bị và lưu dữ liệu mẫu trước giao dịch thử.

**Vì sao cần giữ thông báo lỗi?** Khi PostgreSQL hủy lệnh xóa, dòng nhật ký ghi trong cùng giao dịch cũng có thể bị hủy. Vì vậy, dùng lỗi kèm kết quả đọc lại dữ liệu để chứng minh ca bị chặn. Với lệnh thành công, đối chiếu nhật ký theo lệnh và đối tượng.

## 2. Phạm vi và môi trường

Môi trường. Dùng PostgreSQL 18, SQL và PL/pgSQL. Kế hoạch demo bằng psql. Tú kiểm tra tài khoản có quyền tạo event trigger trên môi trường thực hành.

Tên database. `equipment_loans` dùng cho bài chính của cả nhóm. `drop_table_lab` dùng riêng để Tú thử chặn xóa bằng hai bảng `maintenance_windows` và `drop_test_table`. `equipment_loans_restore` dùng để kiểm tra phục hồi.

### Bảy bảng liên hệ với nhau như thế nào?

| Bảng | Một dòng cho biết điều gì? | Ví dụ hoặc thông tin cần lưu |
| --- | --- | --- |
| `borrowers` | Ai mượn? | Người có mã NM01 |
| `equipment_categories` | Thiết bị thuộc loại nào? | Nhóm máy chiếu |
| `equipment` | Đang nói tới chiếc máy cụ thể nào? | TB01 thuộc nhóm máy chiếu, còn được phép sử dụng. Cần ít nhất 20 thiết bị |
| `loans` | Ai đã mượn máy nào và khi nào? | PM01 nối NM01 với TB01, có thời điểm mượn, hạn trả và thời điểm trả. Cần ít nhất 200 phiếu |
| `loan_deletion_log` | Phiếu đã xóa từng chứa gì? | Mã phiếu, bản chụp dòng cũ, người xóa, thời điểm xóa |
| `maintenance_windows` | Khi nào được phép xóa bảng? | `bat_dau` và `ket_thuc` dùng kiểu `timestamptz` |
| `ddl_audit_log` | Ai vừa thay đổi cấu trúc nào? | Thời điểm, tài khoản, loại lệnh, giai đoạn ghi và đối tượng khi có |

Một người có thể mượn nhiều lần. Mỗi lần mượn một máy tạo một phiếu. Nếu NM01 nhận hai máy thì có hai phiếu, cùng mã người mượn nhưng khác mã thiết bị. Một máy có thể xuất hiện trên nhiều phiếu cũ và tối đa một phiếu chưa trả.

Dùng tên bảng đúng như danh sách khi viết SQL. Hậu chốt tên cột, kiểu dữ liệu và khóa, rồi báo cả nhóm trước khi ghép mã.

### Đọc các thuật ngữ trong mã nguồn

| Thuật ngữ | Hiểu qua bài mượn máy |
| --- | --- |
| ERD, khóa chính (PK), khóa ngoại (FK) | ERD là sơ đồ liên kết các bảng. PK phân biệt từng dòng. FK giúp phiếu tham chiếu đến đúng người và thiết bị có thật |
| Thủ tục (procedure) | Gọi bằng `CALL` để thực hiện một công việc như lập phiếu. Chữ ký thủ tục cho biết tên, thứ tự, kiểu và chiều vào hoặc ra của tham số |
| Hàm (function) | Dùng trong `SELECT` để lấy kết quả. Có hàm trả một số như 2 ngày trễ, có hàm trả nhiều dòng phiếu |
| View và materialized view | View cho phép dùng lại truy vấn. Materialized view lưu kết quả đã tính và cần làm mới bằng `REFRESH MATERIALIZED VIEW` để phản ánh lượt mượn mới |
| BEFORE, AFTER, OLD, NEW | BEFORE chạy trước thao tác, AFTER chạy sau thao tác. OLD là dòng cũ, NEW là dòng mới. Khi gia hạn, so sánh hai dòng để biết hạn trả đã đổi thế nào |
| DDL và command tag | DDL là nhóm lệnh định nghĩa cấu trúc. Command tag là tên loại lệnh, chẳng hạn `ALTER TABLE`. Chỉ nhìn tên loại lệnh chưa biết bảng nào bị sửa |
| Giao dịch và rollback | Các thay đổi trong một giao dịch có thể được hoàn tác cùng nhau. Ví dụ, nếu trigger báo lỗi khi xóa phiếu đang mượn, phiếu vẫn còn |

### Sáu quy tắc nghiệp vụ đề xuất

**R1 – Cấp thiết bị**. Thiết bị phải đang sử dụng. Mỗi thiết bị có tối đa một phiếu chưa trả. Dùng chỉ mục duy nhất áp dụng cho các phiếu có thời điểm trả để trống.

**R2 – Lập phiếu**. `CALL` nhận mã người mượn, một mã thiết bị và số ngày mượn mặc định. Trả mã phiếu qua `INOUT` hoặc `OUT`. Nếu thiết bị không hợp lệ hoặc đã được mượn, báo lỗi và không tạo phiếu. Dùng biến cục bộ và xử lý lỗi theo đề.

**R3 – Gia hạn và trả**. Chỉ gia hạn và trả khi phiếu đang mượn. Thời điểm trả thực tế phải từ lúc mượn đến thời điểm hiện tại của máy chủ. `BEFORE UPDATE` so sánh `OLD/NEW` để chặn việc đổi thiết bị trên phiếu hoặc sửa phiếu đã trả về trạng thái đang mượn.

**R4 – Xóa phiếu**. `AFTER DELETE` lưu dữ liệu cũ (`OLD`) khi xóa phiếu đã trả. Nếu phiếu còn đang mượn, báo lỗi để hủy thao tác xóa.

**R5 – Nhật ký DDL**. Với các DDL PostgreSQL hỗ trợ, lưu thời điểm, người chạy và lệnh. Dùng command tag và định danh đối tượng khi có.

**R6 – Giờ bảo trì**. Chỉ cho phép xóa bảng bằng `DROP TABLE` khi thời điểm thực thi thuộc một cửa sổ [bắt đầu, kết thúc). Dùng múi giờ Asia/Ho_Chi_Minh khi hiển thị. Ca thử tạo cửa sổ tương đối với giờ CSDL để chạy lại được.

## 3. Yêu cầu chung của môn

| Hạng mục | Mức tối thiểu theo đề và cách áp dụng |
| --- | --- |
| Lược đồ và dữ liệu | Ít nhất 6 bảng với PK, FK, `NOT` `NULL` và `CHECK` phù hợp. Ít nhất 20 dòng danh mục và 200 dòng giao dịch. Kế hoạch dùng 20 thiết bị và 200 phiếu. |
| Truy vấn và khung nhìn | Ít nhất 6 truy vấn nghiệp vụ, 1 view thường và 1 materialized view. Ví dụ xem phiếu quá hạn và thống kê lượt mượn. |
| Thủ tục và hàm | Ít nhất 3 thủ tục gọi bằng `CALL` và 3 hàm nghiệp vụ. Cần có hàm trả một giá trị và hàm trả bảng. Hàm trigger không tính vào 3 hàm. |
| Trigger trên bảng | Ít nhất 3 trigger bao phủ `INSERT`, `UPDATE`, `DELETE` và `BEFORE`, `AFTER`. Dùng `OLD/NEW` để chặn ít nhất một vi phạm. |
| Chạy thử và phục hồi | Mỗi thủ tục, hàm và trigger có ca hợp lệ và ca vi phạm, có kỳ vọng và kết quả thực tế. Phục hồi được bản .backup vào CSDL trống. |

Bộ thủ tục cần có tham số IN và `INOUT` hoặc `OUT`, ít nhất một tham số mặc định, biến cục bộ, IF, vòng lặp, `RAISE` `EXCEPTION` và khối `EXCEPTION`. Hàm trả bảng dùng `RETURNS` `TABLE` hoặc `SETOF`. Chi tiết từng tệp nằm trong [bảng bàn giao](PhanCong.md).

## 4. Tiến độ dự kiến

D là ngày thi. Chốt lịch thật ngay khi biết ngày báo cáo. Các mốc dưới đây giả định nhóm có khoảng hai tuần.

| Mốc | Việc cần hoàn thành trước khi chuyển bước |
| --- | --- |
| D−14 đến D−11 | Hậu bàn giao lược đồ và dữ liệu nhỏ gồm 1 người, 2 thiết bị. Toàn gửi lệnh `CALL` mẫu để nhóm thử mượn, gia hạn, trả. Tú và Uy thử hai event trigger trên bảng thử. |
| D−10 đến D−7 | Các thành viên hoàn thành SQL và ca thử thuộc phần mình. Toàn chốt chữ ký `CALL` và lỗi dự kiến. Trang đối chiếu số liệu. Uy xác nhận đã thu được mẫu log `CREATE`, `ALTER` và `DROP`. |
| D−6 đến D−4 | Ghép 01–07. Chạy lại trên máy thứ hai, chốt 10 lệnh DDL, ca bị chặn và bản phục hồi. Mỗi người nộp nội dung báo cáo cho phần mình. |
| D−3 đến D−1 | Ghép PDF, slide và ZIP. Tổng duyệt đủ 20 phút, tập vấn đáp và xử lý lỗi demo. D−1 giữ bản đã chạy thử để đem đi báo cáo. |

### Việc cần làm ngay

- [ ] Tú và Uy thử cài event trigger bằng PostgreSQL 18. Dùng bảng thử và chạy một `DROP TABLE` thành công cùng một ca bị chặn.
- [ ] Hậu gửi lược đồ và dữ liệu thử gồm 1 người, 2 thiết bị. Toàn chạy mượn → gia hạn → trả. Trang dùng chính các phiếu đó để kiểm tra hàm và truy vấn.
- [ ] Cả nhóm xác nhận ngày báo cáo, lịch có thể làm chung và các phần việc muốn đổi theo thế mạnh.

Hậu gửi ERD, khóa, cột, dữ liệu mẫu và hai bảng quản trị cho cả nhóm. Toàn công bố chữ ký `CALL` và cách trả lỗi để Trang dùng dữ liệu nhất quán, Uy viết test. Tú và Uy chốt cách ghi nhận `DROP`, tên trường nhật ký và phạm vi command tag ngay ở lần thử kỹ thuật đầu tiên.

## 5. Tích hợp và kiểm thử

Thứ tự. Chạy 01 → 02 → 03 → 04 → 05 → 06 → 07 trên CSDL trống. View ở tệp 03 đọc trực tiếp bảng. Thủ tục, hàm và view thống nhất cột nguồn ở tệp 01. Ca vi phạm bắt đúng lỗi dự kiến để bộ test vẫn chạy hết; trường hợp sai kỳ vọng phải báo thất bại.

Tạo và sửa cấu trúc. `evt_ghi_nhat_ky_ddl` chạy ở `ddl_command_end`. Uy lấy metadata qua `pg_event_trigger_ddl_commands()`. Trường hợp không có hàng chi tiết, ghi tối thiểu `TG_TAG`. Một câu lệnh có thể tạo nhiều dòng nhật ký.

Xóa bảng. `evt_chan_drop_table` chạy ở `sql_drop` với `TAG` là `DROP TABLE`. Tú kiểm tra cửa sổ bảo trì, phát lỗi nếu ngoài giờ để hủy lệnh. Khi trong giờ, lấy định danh đối tượng bị xóa bằng `pg_event_trigger_dropped_objects()` và ghi vào nhật ký. Đối chiếu log theo pha và lệnh khi có nhiều dòng.

Lỗi và hoàn tác. Với lệnh bị chặn, giữ thông báo lỗi và truy vấn xác nhận bảng, dữ liệu còn nguyên trong minh chứng kiểm thử. Nhật ký ghi trong cùng giao dịch cũng chịu hoàn tác. Thử thêm một DDL thành công rồi `ROLLBACK` để chứng minh.

| Hạng mục | Điều phải chứng minh |
| --- | --- |
| Phần lõi | Mỗi thủ tục, hàm và trigger có ≥ 2 ca, gồm hợp lệ và vi phạm. Ghi mã ca, quy tắc R, câu SQL, kỳ vọng và kết quả thực tế. Với hàm trả tập kết quả, chốt đầu vào bị từ chối hoặc kết quả rỗng đúng hợp đồng. |
| Nhật ký DDL | Chuẩn bị 4 `CREATE TABLE`, 4 `ALTER TABLE` và 2 `DROP TABLE` hợp lệ trên bảng thử. Đối chiếu từng câu với nhật ký, ghi dấu pha. Chạy thêm một DDL lỗi để kiểm tra hành vi của `ddl_command_end`. |
| `DROP` bị chặn | Thử riêng 1 `DROP TABLE` ngoài giờ và xác nhận bảng còn dữ liệu. Thử ở trong giờ và sau giờ kết thúc. Dùng bảng thử có sẵn dữ liệu, giữ kết quả truy vấn và lỗi PostgreSQL. |
| So sánh hai loại trigger | Đối chiếu sự kiện kích hoạt, phạm vi CSDL hay bảng, dữ liệu nhận được (metadata DDL so với `OLD/NEW`), thời điểm chạy và ví dụ thực tế của nhóm. |
| Sao lưu và phục hồi | Tạo tệp .backup bằng `pg_dump` -Fc. Phục hồi bằng `pg_restore` vào CSDL trống khác, rồi kiểm tra số dòng, đối tượng SQL và thử lại cơ chế chặn `DROP TABLE`. |

### Bảng so sánh dùng khi demo

| Tiêu chí | Trigger trên bảng | Event trigger |
| --- | --- | --- |
| Phạm vi | Từng dòng của bảng `loans` trong ví dụ này | Các lệnh DDL được hỗ trợ trong CSDL hiện tại |
| Sự kiện | `INSERT`, `UPDATE`, `DELETE` | `CREATE`, `ALTER`, `DROP` |
| Thời điểm nhóm chọn | `BEFORE` để kiểm tra, `AFTER` để lưu bản chụp khi xóa | `ddl_command_end` để ghi nhận thay đổi, `sql_drop` để xét đối tượng bị xóa |
| Thông tin | `OLD` và `NEW` tùy thao tác | Loại lệnh, pha, định danh đối tượng khi có |
| Ca minh họa | Chặn lập phiếu cho TB02 đã ngừng sử dụng | Chặn `DROP TABLE` ngoài giờ và kiểm tra dữ liệu còn nguyên |

## 6. Báo cáo và hồ sơ nộp

Báo cáo viết. Theo đề, khổ A4, Times New Roman 13, 20–35 trang chưa kể phụ lục. Dùng cấu trúc 7 mục của đề. Mục cài đặt của mỗi người nêu mục đích đối tượng, quy tắc R liên quan, trích đoạn mã chính và bảng kiểm thử. Đưa toàn bộ mã xuống phụ lục.

1. Bìa, danh sách thành viên và bảng phân công có xác nhận.
2. Phân tích nghiệp vụ và quy tắc R1–R6.
3. ERD, lược đồ quan hệ và ràng buộc toàn vẹn.
4. Cài đặt truy vấn, khung nhìn, thủ tục, hàm và trigger.
5. Cơ chế kiểm soát DDL, đối chiếu nhật ký, ca bị chặn và bảng so sánh.
6. Kết quả, hạn chế và hướng mở rộng.
7. Tài liệu tham khảo và phụ lục mã nguồn.

Gói nộp. Theo PDF, nộp NhomXX_DT24.zip trên itedu.com.vn vào ngày thi sau khi báo cáo. Tệp ZIP gồm PDF báo cáo, thư mục src/ chứa 7 tệp SQL và [README.md](../src/README.md), tệp .backup, slide, nhật ký nhóm và lịch sử commit nếu dùng Git. XX là số nhóm theo danh sách lớp.

### Kịch bản 20 phút

| Thời lượng | Người trình bày và nội dung |
| --- | --- |
| 10 phút trình bày | Tú mở bài và giải thích quy tắc bảo trì. Hậu trình bày ERD. Toàn trình bày luồng mượn–trả và xử lý lỗi. Trang trình bày truy vấn, view và hàm. Uy so sánh event trigger với trigger bảng. |
| 5 phút demo | Toàn chạy `CALL` lập phiếu hoặc xử lý một ca lỗi. Trang mở kết quả nghiệp vụ. Tú chạy `DROP TABLE` ngoài giờ và trong giờ trên bảng thử. Uy mở nhật ký DDL và đối chiếu kết quả. |
| 5 phút vấn đáp | Mỗi người chuẩn bị giải thích và sửa một điều kiện trong đối tượng mình đứng tên. Hậu chuẩn bị phần ràng buộc và trigger cấp thiết bị. |

## Tài liệu đối chiếu

[Đề bài](HQTCSDL.pdf), trang 1–2, 10 và 13–16.

PostgreSQL 18, mục 38.1 Event Trigger Behavior, mục 9.30 Event Trigger Functions, `CREATE` `EVENT` `TRIGGER`, `pg_dump` và `pg_restore`.
