# Nguyễn Triệu Phúc Uy · Nhật ký xóa đăng ký và thay đổi cấu trúc

**DT24 · 25/12/2026 · PostgreSQL 18.6 · Asia/Ho_Chi_Minh** · [Slide của Uy và ghi chú thuyết trình](Slide_Uy_R4_R5.pptx)

Nhánh `uy` bổ sung U-R5-04 vào 54 ca của `main` tại `791c7e5`. Chạy [01–07 trên CSDL trống](../src/README.md) rồi chạy lại [07](../src/07_tests.sql): **55/55 ca đạt ở mỗi lượt**. Đây là kết quả kiểm thử nhánh, không phải kết quả phục hồi bản sao lưu chung.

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

Trước khi sửa, tài khoản thường có quyền tạo bảng trong schema riêng vẫn gặp `42501: permission denied for table ddl_audit_log`. Nguyên nhân là `evt_ghi_nhat_ky_ddl` gọi hàm ghi nhật ký bằng quyền người chạy DDL. Lỗi ghi nhật ký khiến cả lệnh `CREATE TABLE` bị hủy.

`SECURITY DEFINER` cho phép hàm ghi bằng quyền của chủ hàm, không cần cấp `INSERT` trên nhật ký cho người tạo bảng. Trong hàm, `current_user` là chủ hàm nên không dùng giá trị mặc định của cột `nguoi_thuc_hien`. Cả hai nhánh đều ghi `session_user`, tức tài khoản của phiên. `search_path` được cố định, với `pg_catalog` trước tiên và `pg_temp` cuối cùng. Chỉ cho phép các vai trò tin cậy tạo đối tượng trong `public`.

```sql
-- Tac gia: Nguyễn Triệu Phúc Uy
CREATE OR REPLACE FUNCTION evt_ghi_nhat_ky_ddl_fn()
RETURNS event_trigger
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
    INSERT INTO public.ddl_audit_log
        (nguoi_thuc_hien, command_tag, pha, doi_tuong, schema_name, object_type, command)
    SELECT session_user, d.command_tag, TG_EVENT, d.object_identity, d.schema_name, d.object_type, current_query()
    FROM pg_catalog.pg_event_trigger_ddl_commands() AS d;

    -- DROP TABLE có thể không trả dòng chi tiết. Định danh khi xóa do sql_drop ghi.
    IF NOT FOUND THEN
        INSERT INTO public.ddl_audit_log (nguoi_thuc_hien, command_tag, pha, command)
        VALUES (session_user, TG_TAG, TG_EVENT, current_query());
    END IF;
END;
$$;
```

`current_query()` trả về văn bản máy chủ nhận được, có thể là cả một khối SQL. Tệp 07 gửi riêng từng lệnh có mã D01–D10. `transaction_id` giúp tách các lần chạy, không dùng để đếm số lệnh trong một lần chạy.

### Kết quả của Uy

`a` là mã lấy từ `CALL sp_dang_ky`, không phải hằng số. Lần dựng mới nhận `210`, lần chạy lại nhận `223`. Phần nghiệp vụ kết thúc bằng `ROLLBACK` nên không xóa dữ liệu mẫu; số tự tăng không lùi lại.

| Mã | Câu lệnh hoặc thao tác | Kỳ vọng | Thực tế trên CSDL dựng mới |
| --- | --- | --- | --- |
| U01 | `DELETE FROM registrations WHERE ma_dk=a` khi chưa hủy | Từ chối xóa, giữ nguyên đăng ký | `[23514] Đăng ký 210 còn hiệu lực`. Toàn bộ dòng khớp trước khi xóa, không có log. |
| U02 | `CALL sp_huy_dang_ky(ARRAY[a,b])` rồi xóa dòng `a` | Hủy chưa tạo log. Xóa lưu đúng một bản chụp | Dòng 210 đã mất, JSONB khớp `OLD`, người xóa `postgres`, thời điểm nằm trong lần thử. |
| U-R5-01 | D01–D10 trong tệp 07 | Khớp lệnh, người chạy, pha và đối tượng khi có | 10 lệnh, 11 dòng `ddl_command_end`, gồm chỉ mục D01. |
| U-R5-02 | Lặp `ALTER TABLE dt24_uy.drop_test_table ADD COLUMN ghi_chu text` | Trùng cột, không tăng số log | Lỗi `42701`; trước và sau đều có 10 dòng trong giao dịch ở bước này. |
| U-R5-03 | Thêm `cot_tam` vào `dt24_uy.hoc_phan` rồi `ROLLBACK TO truoc_alter` | Hoàn tác cả cột và log | Có cả hai trước khi hoàn tác, không còn cả hai sau đó. |
| U-R5-04 | `CREATE TABLE dt24_uy_r5.dang_ky_thu (id integer)` rồi tạo và xóa chỉ mục | Chủ bảng không có quyền ghi log trực tiếp. Cả `CREATE TABLE` và `DROP INDEX` ghi đúng tài khoản phiên | Đạt. Nhật ký ghi `dt24_uy_10428` ở lượt đầu, `dt24_uy_3552` ở lượt sau, không phải `postgres`. |

**Cách kiểm tra U-R5-04.** Tệp 07 dùng quyền quản trị tạo tài khoản `NOSUPERUSER` có tên theo PID và một schema riêng. `SET LOCAL SESSION AUTHORIZATION` đổi cả `session_user` lẫn `current_user`; chỉ dùng `SET ROLE` sẽ không đổi `session_user`. Sau `RESET SESSION AUTHORIZATION`, quản trị viên kiểm tra chủ bảng, quyền `INSERT` và log của chính giao dịch này. `ROLLBACK` dọn cả tài khoản, schema và log nên ca này không lẫn vào D01–D10.

Kiểm tra riêng bằng kết nối psql đăng nhập trực tiếp với `dt24_r5_login` cũng cho kết quả sau. `DROP INDEX` kiểm tra nhánh `IF NOT FOUND` mà không cần thay đổi lịch bảo trì.

| `command_tag` | `doi_tuong` tại `ddl_command_end` | `nguoi_thuc_hien` | Quyền `INSERT` trực tiếp trên `ddl_audit_log` |
| --- | --- | --- | --- |
| `CREATE TABLE` | `dt24_uy_r5.dang_ky_thu` | `dt24_r5_login` | Không |
| `CREATE INDEX` | `dt24_uy_r5.idx_uy_thu` | `dt24_r5_login` | Không |
| `DROP INDEX` | `NULL` | `dt24_r5_login` | Không |

## Mục 5 · Đối chiếu trigger và nhật ký DDL

| Tiêu chí | Trigger trên bảng | Event trigger |
| --- | --- | --- |
| Phạm vi | R4 chạy cho từng dòng của `registrations` | R5 chạy trên các lệnh DDL được hỗ trợ trong CSDL hiện tại |
| Sự kiện | `INSERT`, `UPDATE`, `DELETE` | `CREATE`, `ALTER`, `DROP` và các DDL khác được hỗ trợ |
| Thời điểm | `BEFORE` kiểm tra, `AFTER DELETE` lưu dòng cũ | Với `DROP TABLE`, `sql_drop` chạy trước `ddl_command_end`, cả hai trước `COMMIT` |
| Thông tin | `OLD` khi xóa, `NEW` khi thêm, cả hai khi sửa | `TG_EVENT`, `TG_TAG` và thông tin đối tượng theo từng pha |
| Ví dụ trong [demo](../demo/Demo.sql) | Bước 3: xóa dòng đã hủy, xem `anh_chup` | Bước 4: xem ai thêm cột; bước 6: đối chiếu hai pha khi xóa bảng |

**Vì sao 10 lệnh có 15 dòng nhật ký?** Hai lượt mới (giao dịch `897`, `956`) đều có 11 dòng `ddl_command_end` và 4 dòng `sql_drop`. Bảng dưới dùng mã của [CSV đã bàn giao](NhatKy_DDL_Uy.csv) ở giao dịch `1020` trên bản `208caa1` để đối chiếu với [minh chứng phục hồi cũ](../backup/KetQua_DangKyHocPhan.txt). Mã nhật ký và giờ thực thi sẽ khác khi chạy lại.

| Mã | Thao tác | `sql_drop` (Tú) | `ddl_command_end` (Uy) |
| --- | --- | --- | --- |
| D01 | Tạo `drop_test_table` có khóa chính | — | 7: bảng, 8: chỉ mục `drop_test_table_pkey` |
| D02–D04 | Tạo `hoc_phan`, `lop`, `sinh_vien` | — | 9, 10, 11 |
| D05–D08 | Thêm `ghi_chu`, `ten_hoc_phan`, `ten_lop`, `ho_ten` | — | 12, 13, 14, 15 |
| D09 | Xóa `drop_test_table` | 17: tên bảng | 18: `DROP TABLE` |
| D10 | Xóa ba bảng còn lại bằng một lệnh | 19, 20, 21: ba tên bảng | 22: `DROP TABLE` |

Ví dụ, dòng 12 lúc `15:36:13.117968+07` ghi `ALTER TABLE` trên `dt24_uy.drop_test_table`. Cột `command` cho biết chính xác cột thêm vào là `ghi_chu`. Với D09 và D10, định danh từng bảng nằm ở `sql_drop`; pha cuối không trả chi tiết nên chỉ ghi loại lệnh và văn bản SQL cùng thông tin chung.

### Đối chiếu với R6 của Tú

Ở cả hai ca ngoài giờ, cùng tài khoản chạy `DROP TABLE dt24_uy.drop_test_table;` và nhận `[P6001] R6 - Ngoài giờ bảo trì, không được xóa bảng bằng DROP TABLE`. PostgreSQL hoàn tác cả lệnh bị chặn và các dòng nhật ký do chính lệnh đó tạo ra. Vì vậy tệp 07 bắt đúng mã lỗi và kiểm tra dữ liệu trước khi thử trong giờ:

```sql
SELECT current_user, id, ghi_chu FROM dt24_uy.drop_test_table;
-- postgres | 24 | DT24
```

Ở lượt mới lúc 17:19:52 (+07), hai cửa sổ thử lần lượt chưa mở và đã hết hạn. D09 chạy trong khung 17:14:52–17:24:52 (giờ hiển thị đến giây), `to_regclass('dt24_uy.drop_test_table')` trả `NULL`.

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

Để thử U-R5-04, dựng mới từ SQL đã sửa. Bản sao lưu trước lần sửa R5 còn chứa hàm cũ. Tú sẽ tạo lại bản chung sau khi ghép các nhánh.

**Nhật ký 25/12/2026 · Nguyễn Triệu Phúc Uy:** Rà R4–R5, đối chiếu D01–D10 và thử phục hồi bản đầu. Sau khi ghép `791c7e5`, tái hiện lỗi `42501`, sửa quyền ghi và tên tài khoản ở cả hai nhánh R5, bổ sung U-R5-04 và chạy lại trên PostgreSQL 18.6.

PostgreSQL 18: [Trigger Functions](https://www.postgresql.org/docs/18/plpgsql-trigger.html) · [Event Trigger Behavior](https://www.postgresql.org/docs/18/event-trigger-definition.html) · [Event Trigger Functions](https://www.postgresql.org/docs/18/functions-event-triggers.html) · [SECURITY DEFINER](https://www.postgresql.org/docs/18/sql-createfunction.html#SQL-CREATEFUNCTION-SECURITY) · [SET SESSION AUTHORIZATION](https://www.postgresql.org/docs/18/sql-set-session-authorization.html).
