# Nguyễn Triệu Phúc Uy · Nhật ký xóa đăng ký và thay đổi cấu trúc

**DT24 · 25/12/2026 · PostgreSQL 18.6 · Asia/Ho_Chi_Minh**

Trên dữ liệu mẫu, [bộ kiểm thử](../src/07_tests.sql) đạt **41/41 ca** cả khi dựng mới và sau phục hồi. [Nhật ký CSV](NhatKy_DDL_Uy.csv) ghi lại 10 lệnh D01–D10 ở giao dịch `1020` của bản dựng mới. [Kết quả phục hồi](../backup/KetQua_DangKyHocPhan.txt) đối chiếu bản này với `course_registration_restore`.

## Mục 4 · Cài đặt và kiểm thử R4, R5

### R4 · Phân biệt hủy đăng ký với xóa dòng

SV41 đã chuyển sang HP01-B. Khi SV41 hủy, `sp_huy_dang_ky` chỉ cập nhật `huy_luc`. Dòng vẫn còn trong `registrations`, chưa có bản chụp xóa. Chỉ khi chạy `DELETE` thì `trg_nhat_ky_xoa_dang_ky` mới gọi `fn_nhat_ky_xoa_dang_ky()` cho từng dòng. Đoạn chính trong [tệp 06](../src/06_triggers.sql):

```sql
IF OLD.huy_luc IS NULL THEN
    RAISE EXCEPTION 'Đăng ký % còn hiệu lực', OLD.ma_dk USING ERRCODE = '23514';
END IF;
INSERT INTO public.registration_deletion_log (ma_dk, anh_chup)
VALUES (OLD.ma_dk, to_jsonb(OLD));
```

`AFTER DELETE` vẫn nằm trong giao dịch. Nếu một dòng còn hiệu lực, lỗi `23514` hủy cả câu xóa. Với dòng đã hủy, `OLD` chứa đầy đủ giá trị ngay trước khi xóa. Hai cột mặc định `nguoi_xoa` và `thoi_diem_xoa` ghi `current_user` và `clock_timestamp()`.

### R5 · Ghi nhật ký lệnh DDL

`evt_ghi_nhat_ky_ddl` gọi `evt_ghi_nhat_ky_ddl_fn()` ở `ddl_command_end`. Mỗi dòng do PostgreSQL trả về được ghi kèm pha, loại lệnh và định danh đối tượng. Nếu không có dòng chi tiết, `TG_TAG` vẫn cho biết loại lệnh.

```sql
INSERT INTO public.ddl_audit_log
    (command_tag, pha, doi_tuong, schema_name, object_type, command)
SELECT d.command_tag, TG_EVENT, d.object_identity, d.schema_name, d.object_type, current_query()
FROM pg_catalog.pg_event_trigger_ddl_commands() AS d;
IF NOT FOUND THEN
    INSERT INTO public.ddl_audit_log (command_tag, pha, command)
    VALUES (TG_TAG, TG_EVENT, current_query());
END IF;
```

`current_query()` trả về văn bản máy chủ nhận được, có thể là cả một khối SQL. Tệp 07 gửi riêng từng lệnh có mã D01–D10. `transaction_id` giúp tách các lần chạy, không dùng để đếm số lệnh trong một lần chạy.

### Kết quả của Uy

`a` là mã lấy từ `CALL sp_dang_ky`, không phải hằng số. Lần dựng mới nhận `205`, lần chạy trên bản phục hồi nhận `213`. Phần nghiệp vụ kết thúc bằng `ROLLBACK` nên không xóa dữ liệu mẫu; số tự tăng không lùi lại.

| Mã | Câu lệnh hoặc thao tác | Kỳ vọng | Thực tế trên CSDL dựng mới |
| --- | --- | --- | --- |
| U01 | `DELETE FROM registrations WHERE ma_dk=a` khi chưa hủy | Từ chối xóa, giữ nguyên đăng ký | `[23514] Đăng ký 205 còn hiệu lực`. Toàn bộ dòng khớp trước khi xóa, không có log. |
| U02 | `CALL sp_huy_dang_ky(ARRAY[a,b])` rồi xóa dòng `a` | Hủy chưa tạo log. Xóa lưu đúng một bản chụp | Dòng 205 đã mất, JSONB khớp `OLD`, người xóa `postgres`, thời điểm nằm trong lần thử. |
| U-R5-01 | D01–D10 trong tệp 07 | Khớp lệnh, người chạy, pha và đối tượng khi có | 10 lệnh, 11 dòng `ddl_command_end`, gồm chỉ mục D01. |
| U-R5-02 | Lặp `ALTER TABLE dt24_uy.drop_test_table ADD COLUMN ghi_chu text` | Trùng cột, không tăng số log | Lỗi `42701`; trước và sau đều có 10 dòng trong giao dịch ở bước này. |
| U-R5-03 | Thêm `cot_tam` vào `dt24_uy.hoc_phan` rồi `ROLLBACK TO truoc_alter` | Hoàn tác cả cột và log | Có cả hai trước khi hoàn tác, không còn cả hai sau đó. |

## Mục 5 · Đối chiếu trigger và nhật ký DDL

| Tiêu chí | Trigger trên bảng | Event trigger |
| --- | --- | --- |
| Phạm vi | R4 chạy cho từng dòng của `registrations` | R5 chạy trên các lệnh DDL được hỗ trợ trong CSDL hiện tại |
| Sự kiện | `INSERT`, `UPDATE`, `DELETE` | `CREATE`, `ALTER`, `DROP` và các DDL khác được hỗ trợ |
| Thời điểm | `BEFORE` kiểm tra, `AFTER DELETE` lưu dòng cũ | Với `DROP TABLE`, `sql_drop` chạy trước `ddl_command_end`, cả hai trước `COMMIT` |
| Thông tin | `OLD` khi xóa, `NEW` khi thêm, cả hai khi sửa | `TG_EVENT`, `TG_TAG` và thông tin đối tượng theo từng pha |
| Ví dụ trong [demo](../demo/Demo.sql) | Bước 3: xóa dòng đã hủy, xem `anh_chup` | Bước 4: xem ai thêm cột; bước 6: đối chiếu hai pha khi xóa bảng |

**Vì sao 10 lệnh có 15 dòng nhật ký?** [CSV](NhatKy_DDL_Uy.csv) giữ nguyên câu SQL, mã nhật ký và thời điểm từng dòng. Tài khoản `postgres` thực hiện các lệnh sau trên schema `dt24_uy`:

| Mã | Thao tác | `sql_drop` (Tú) | `ddl_command_end` (Uy) |
| --- | --- | --- | --- |
| D01 | Tạo `drop_test_table` có khóa chính | — | 7: bảng, 8: chỉ mục `drop_test_table_pkey` |
| D02–D04 | Tạo `hoc_phan`, `lop`, `sinh_vien` | — | 9, 10, 11 |
| D05–D08 | Thêm `ghi_chu`, `ten_hoc_phan`, `ten_lop`, `ho_ten` | — | 12, 13, 14, 15 |
| D09 | Xóa `drop_test_table` | 17: tên bảng | 18: `DROP TABLE` |
| D10 | Xóa ba bảng còn lại bằng một lệnh | 19, 20, 21: ba tên bảng | 22: `DROP TABLE` |

Ví dụ, dòng 12 lúc `15:36:13.117968+07` ghi `ALTER TABLE` trên `dt24_uy.drop_test_table`. Cột `command` cho biết chính xác cột thêm vào là `ghi_chu`. Với D09 và D10, định danh từng bảng nằm ở `sql_drop`; pha cuối không trả chi tiết nên chỉ ghi loại lệnh và văn bản SQL cùng thông tin chung.

### Đối chiếu với R6 của Tú

Ở cả hai ca ngoài giờ, cùng tài khoản chạy `DROP TABLE dt24_uy.drop_test_table;` và nhận `[P6001] R6 - Ngoài giờ bảo trì, không được DROP TABLE`. PostgreSQL hoàn tác cả lệnh bị chặn và các dòng nhật ký do chính lệnh đó tạo ra. Vì vậy tệp 07 bắt đúng mã lỗi và kiểm tra dữ liệu trước khi thử trong giờ:

```sql
SELECT current_user, id, ghi_chu FROM dt24_uy.drop_test_table;
-- postgres | 24 | DT24
```

Lúc 15:36:13 (+07), hai cửa sổ thử lần lượt chưa mở và đã hết hạn. D09 chạy trong khung 15:31:13–15:41:13 (giờ hiển thị đến giây), `to_regclass('dt24_uy.drop_test_table')` trả `NULL`.

### Xem lại trên máy thực hành

[Dựng 01–07 hoặc phục hồi](../src/README.md) bằng psql. Sau khi chạy 07, dùng truy vấn sau để chỉ lấy **lượt mới nhất**, không cộng dồn 10 lệnh gốc và 10 lệnh chạy lại sau phục hồi:

```sql
SELECT substring(command FROM 4 FOR 3) AS ma_ca, ma_nhat_ky, thoi_diem,
       nguoi_thuc_hien, command_tag, pha, doi_tuong, command, transaction_id
FROM ddl_audit_log
WHERE transaction_id = (
    SELECT transaction_id FROM ddl_audit_log
    WHERE command LIKE '/* D01 */%' ORDER BY ma_nhat_ky DESC LIMIT 1
) AND command LIKE '/* D%'
ORDER BY ma_nhat_ky;
```

Bản `backup/course_registration.backup` được Git bỏ qua. Khi bàn giao, gửi tệp này riêng kèm [kết quả đối chiếu](../backup/KetQua_DangKyHocPhan.txt). Sau phục hồi, **không nạp lại 01–06**.

**Nhật ký 25/12/2026 · Nguyễn Triệu Phúc Uy:** Rà R4–R5 theo lược đồ đăng ký học phần, bổ sung kiểm tra U01–U02 và U-R5, đối chiếu nhật ký D01–D10, sao lưu và chạy lại 07 trên CSDL phục hồi.

PostgreSQL 18: [Trigger Functions](https://www.postgresql.org/docs/18/plpgsql-trigger.html) · [Event Trigger Behavior](https://www.postgresql.org/docs/18/event-trigger-definition.html) · [Event Trigger Functions](https://www.postgresql.org/docs/18/functions-event-triggers.html) · [pg_dump](https://www.postgresql.org/docs/18/app-pgdump.html) · [pg_restore](https://www.postgresql.org/docs/18/app-pgrestore.html).
