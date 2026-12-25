# Lê Trung Hậu (MSSV: 3120224052) · Lược đồ, dữ liệu mẫu và kiểm tra đăng ký (R1)

**DT24 · 25/12/2026 · PostgreSQL 18.6 · Asia/Ho_Chi_Minh**

Tài liệu bàn giao và nháp nội dung báo cáo cho phần việc của **Lê Trung Hậu** (MSSV: `3120224052`) theo [PhanCong.md](PhanCong.md) và [YeuCau.md](YeuCau.md): **Mục 2** (Phân tích bài toán, quy tắc R1–R6), **Mục 3** (Thiết kế CSDL: ERD, lược đồ quan hệ, ràng buộc toàn vẹn, dữ liệu mẫu) và **Mục 4** (Hàm hỗ trợ `kiem_tra_lop`, hai trigger R1 `trg_kiem_tra_dang_ky` và `trg_kiem_tra_si_so_lop`, cùng bộ ca thử `H01`–`H14b`).

---

## 1. Thông tin bàn giao nhanh cho nhóm

- **Thành viên:** Lê Trung Hậu — **MSSV:** `3120224052` (nhánh Git: `hau`).

- **Các tệp phụ trách:** [01_schema.sql](../src/01_schema.sql), [02_data.sql](../src/02_data.sql), phần R1 (`kiem_tra_lop`, `fn_kiem_tra_dang_ky`, `trg_kiem_tra_dang_ky`, `fn_kiem_tra_si_so_lop`, `trg_kiem_tra_si_so_lop`) trong [06_triggers.sql](../src/06_triggers.sql) và các ca `H01`–`H14b` trong [07_tests.sql](../src/07_tests.sql).
- **Trạng thái kiểm thử thực tế (PostgreSQL 18.6, ngày 25/12/2026):**
  - Chạy tuần tự `01_schema.sql` → `07_tests.sql` trên CSDL trống `course_registration`: **56/56 ca PASS** (gồm 19 ca `H01`–`H14b` của Hậu và 37 ca của Trang, Toàn, Uy, Tú), không lỗi.
  - Chạy [demo/Demo.sql](../demo/Demo.sql) trên `course_registration`: hoàn tất đủ 6 bước, hoàn tác sạch cuối phiên.
  - Sao lưu `pg_dump -Fc`, phục hồi `pg_restore --exit-on-error --no-owner` vào `course_registration_restore` và chạy lại `07_tests.sql`: **56/56 ca PASS**.
  - Kiểm tra tương thích [lab/tu](../lab/tu/README.md) (`setup.sql` dùng `01_schema.sql` + khối R6 của `06_triggers.sql` + `tests.sql`): **9/9 ca `TU01`–`TU09` PASS**.
- **Quy ước dữ liệu dùng chung cho Toàn, Trang, Uy, Tú:**
  - Đăng ký còn hiệu lực được nhận biết bằng `registrations.huy_luc IS NULL`. Chỉ các dòng này mới tính vào sĩ số lớp và tổng tín chỉ của sinh viên.
  - Lớp đủ điều kiện nhận đăng ký phải có `course_classes.mo_dang_ky = true` và số lượt hiệu lực hiện tại nhỏ hơn `si_so_toi_da`.
  - Hai bảng quản trị gửi Uy và Tú dùng cho R5–R6: `maintenance_windows(ma_cua_so, bat_dau, ket_thuc, mo_ta)` và `ddl_audit_log(ma_nhat_ky, thoi_diem, nguoi_thuc_hien, command_tag, pha, doi_tuong, schema_name, object_type, command, transaction_id)`.

| Mã mẫu | Trạng thái trong `02_data.sql` | Vai trò khi kiểm thử và demo |
| --- | --- | --- |
| `SV01`–`SV40` | `hoat_dong = true`, mỗi SV học 5 học phần (tổng 200 lượt) | `SV01` có 14 tín chỉ (`HP01`–`HP05`), dùng đối chiếu truy vấn Q1, Q6 và hàm `fn_tong_tin_chi` |
| `SV41`–`SV49` | `hoat_dong = true`, 0 lượt đăng ký (9 SV) | `SV41` dùng cho ca hợp lệ `H08`, `R2-01` và toàn bộ kịch bản demo; `SV42` dùng thử tranh chỗ cuối khi `HP01-A` đã đầy |
| `SV50` | `hoat_dong = false`, 0 lượt đăng ký | Dùng thử ca sinh viên bị khóa `H05` (`SQLSTATE 23514`) |
| `HP01-A` | `si_so_toi_da = 11`, `mo_dang_ky = true`, đã có 10 SV | Còn đúng **1 chỗ** — dùng cho ca hợp lệ `H08`, thử hạ sức chứa `H14a`–`H14b`, lấy chỗ cuối `R2-01` và demo tranh chỗ |
| `HP01-B` | `si_so_toi_da = 15`, `mo_dang_ky = true`, 0 SV | Lớp đích cùng môn `HP01` khi chuyển lớp (`R3-02`) |
| `HP02-A` | `si_so_toi_da = 10`, `mo_dang_ky = true`, đã có 10 SV | Lớp **đã đầy** (`0` chỗ trống) — dùng cho `H03`, `Q3` và `R3-03` |
| `HP03-A` | `si_so_toi_da = 15`, `mo_dang_ky = true`, đã có 10 SV | Còn 5 chỗ mở — đối chiếu với `HP03-B` trong `T06` (`cho_con_mo = 5`) |
| `HP03-B` | `si_so_toi_da = 15`, `mo_dang_ky = false`, 0 SV | Còn ghế vật lý nhưng **đã đóng đăng ký** — dùng cho `H04` và phân biệt lớp đầy với lớp đóng |

---

## 2. Mục 2 Báo cáo · Phân tích bài toán

### 2.1. Mô tả nghiệp vụ

Trong một đợt đăng ký học phần của học kỳ, phòng đào tạo mở các lớp học phần từ danh mục học phần có sẵn để sinh viên lựa chọn. Hệ thống cơ sở dữ liệu xây dựng trên **PostgreSQL 18** cần đáp ứng đồng thời hai nhóm yêu cầu:

1. **Nghiệp vụ đăng ký học phần (phần lõi CLO1–CLO4):**
   - Quản lý danh sách sinh viên, danh mục học phần (kèm số tín chỉ), các lớp học phần (kèm sĩ số tối đa và trạng thái mở/đóng) và lịch sử đăng ký/hủy học phần.
   - Phân biệt rõ **học phần** và **lớp học phần**: ví dụ `HP01` là học phần *Hệ quản trị cơ sở dữ liệu* (3 tín chỉ), được mở thành hai lớp `HP01-A` và `HP01-B`. Khi sinh viên chuyển từ `HP01-A` sang `HP01-B`, sĩ số hai lớp thay đổi nhưng tổng số tín chỉ của sinh viên vẫn là 3.
   - Hỗ trợ tra cứu sĩ số, số chỗ còn mở, tổng tín chỉ theo sinh viên; thực hiện đăng ký mới, chuyển lớp cùng môn, hủy đăng ký giữ lại lịch sử (`huy_luc`), và lưu bản chụp khi xóa vật lý bản ghi đã hủy.
2. **Trọng tâm đề tài DT24 — Kiểm soát thay đổi cấu trúc (DDL):**
   - Tự động ghi nhận tài khoản thực hiện, thời điểm, loại lệnh (`command_tag`), pha sự kiện và định danh đối tượng bị ảnh hưởng đối với các lệnh DDL được PostgreSQL hỗ trợ (`CREATE`, `ALTER`, `DROP`…).
   - Tự động chặn việc làm mất bảng qua `DROP TABLE`, `DROP SCHEMA CASCADE` và `DROP OWNED` ngoài khung giờ bảo trì để ngăn rủi ro mất toàn bộ bảng dữ liệu nghiệp vụ như `registrations`.

**Tình huống xuyên suốt của hệ thống:** `SV41` ban đầu có 0 tín chỉ; `HP01-A` còn đúng 1 chỗ (10/11). Khi `SV41` đăng ký vào `HP01-A`, sĩ số đạt 11/11 nên `SV42` bị từ chối vì lớp đầy. `SV41` chuyển sang `HP01-B` bằng một lệnh `UPDATE` (giữ nguyên mã đăng ký `ma_dk`, tổng tín chỉ vẫn là 3, `HP01-A` trống lại 1 chỗ). Khi `SV41` hủy học phần, hệ thống cập nhật `huy_luc`, tổng tín chỉ về 0 nhưng bản ghi lịch sử vẫn còn. Khi quản trị viên xóa vật lý bản ghi đã hủy đó, trigger bảng ghi lại bản chụp `OLD`; còn khi thao tác cấu trúc (`CREATE`/`ALTER`/`DROP TABLE`), event trigger ghi nhật ký DDL và chặn `DROP TABLE` ngoài khung giờ bảo trì với mã lỗi `P6001`.

### 2.2. Phạm vi và giới hạn bài toán

- Mô hình tập trung vào **một đợt đăng ký trong một học kỳ** với dữ liệu giả lập (50 sinh viên, 20 học phần, 40 lớp học phần, 200 lượt đăng ký), không chứa thông tin cá nhân thật.
- **Không nằm trong phạm vi cài đặt:** kiểm tra trùng thời khóa biểu, tính học phí, môn học tiên quyết và trần tín chỉ tối đa theo học kỳ.
- Trạng thái `mo_dang_ky` trên bảng `course_classes` quyết định quyền mở/đóng đăng ký của từng lớp.
- Quy tắc chặn xóa bảng `R6` áp dụng khung bảo trì cho thao tác làm mất bảng qua `DROP TABLE`, `DROP SCHEMA CASCADE` và `DROP OWNED` (bỏ qua bảng tạm và schema không chứa bảng); không bao phủ `TRUNCATE`, `DELETE`, `DROP EXTENSION` hay `DROP DATABASE`.

### 2.3. Danh sách quy tắc nghiệp vụ (R1–R6)

| Mã | Tên quy tắc | Nội dung kiểm soát | Cơ chế cài đặt trong CSDL | Phụ trách |
| --- | --- | --- | --- | --- |
| **R1** | Kiểm tra điều kiện đăng ký và sĩ số | Khi thêm đăng ký: sinh viên phải tồn tại và đang hoạt động (`hoat_dong = true`), đăng ký chưa ở trạng thái hủy (`huy_luc IS NULL`), lớp tồn tại, thuộc đúng học phần, đang mở (`mo_dang_ky = true`) và còn chỗ (`si_so < si_so_toi_da`). Khóa dòng lớp bằng `FOR UPDATE` trước khi đếm để tuần tự hóa tranh chấp chỗ cuối ở mức `READ COMMITTED`. Khi cập nhật `course_classes.si_so_toi_da`, không cho hạ sức chứa xuống dưới số sinh viên đang đăng ký hiệu lực (`23514`). | Ràng buộc bảng (`01_schema.sql`), hàm `kiem_tra_lop`, trigger `BEFORE INSERT` `trg_kiem_tra_dang_ky` và trigger `BEFORE UPDATE OF si_so_toi_da` `trg_kiem_tra_si_so_lop` (`06_triggers.sql`) | Lê Trung Hậu |
| **R2** | Duy nhất mỗi học phần và đăng ký qua thủ tục | Mỗi cặp `(ma_sv, ma_hp)` chỉ được có tối đa một đăng ký còn hiệu lực (`huy_luc IS NULL`). Sau khi hủy, sinh viên được đăng ký lại. Thủ tục `sp_dang_ky` nhận mã sinh viên, mã lớp, ghi chú tùy chọn và trả `ma_dk` qua `INOUT`. | Partial unique index `uq_sv_hoc_phan` (`01_schema.sql`) + thủ tục `sp_dang_ky` (`04_procedures.sql`) | Lê Trung Hậu & Nguyễn Đức Toàn |
| **R3** | Chuyển lớp và hủy đăng ký nguyên tử | Chuyển giữa hai lớp cùng học phần bằng một lệnh `UPDATE`; nếu lớp đích đầy hoặc đóng thì hoàn tác và giữ nguyên lớp cũ. Cấm sửa đăng ký đã hủy, cấm khôi phục (`huy_luc` về `NULL`), cấm đổi `ma_sv`/`ma_hp`/`dang_ky_luc`, cấm hủy ở tương lai. Hủy nhiều mã trong một `CALL`: một mã sai làm hoàn tác cả danh sách. | Thủ tục `sp_chuyen_lop`, `sp_huy_dang_ky` (`04_procedures.sql`) + trigger `BEFORE UPDATE` `trg_bao_ve_dang_ky` tái sử dụng `kiem_tra_lop` (`06_triggers.sql`) | Nguyễn Đức Toàn |
| **R4** | Bảo vệ xóa vật lý và lưu bản chụp | Chỉ cho phép `DELETE` bản ghi đã hủy (`OLD.huy_luc IS NOT NULL`); xóa bản ghi còn hiệu lực sẽ phát lỗi `23514` và hoàn tác. Khi xóa hợp lệ, lưu toàn bộ `OLD` dạng `jsonb` cùng người xóa và thời điểm vào `registration_deletion_log`. | Trigger `AFTER DELETE` `trg_nhat_ky_xoa_dang_ky` (`06_triggers.sql`) | Nguyễn Triệu Phúc Uy |
| **R5** | Nhật ký thay đổi cấu trúc (DDL) | Tự động ghi nhận các lệnh DDL được PostgreSQL hỗ trợ tại sự kiện `ddl_command_end` qua `pg_event_trigger_ddl_commands()` vào `ddl_audit_log`. Nếu pha cuối không trả chi tiết đối tượng (như `DROP TABLE`), vẫn ghi tối thiểu `TG_TAG`, `TG_EVENT` và câu lệnh. Một lệnh có thể sinh nhiều dòng nhật ký. | Event trigger `evt_ghi_nhat_ky_ddl` (`06_triggers.sql`) | Nguyễn Triệu Phúc Uy |
| **R6** | Chặn xóa bảng ngoài giờ bảo trì | Chỉ cho phép xóa bảng bằng `DROP TABLE`, `DROP SCHEMA CASCADE` hoặc `DROP OWNED` khi thời điểm kiểm tra thỏa `bat_dau <= t < ket_thuc` (nửa mở) trong `maintenance_windows` (bỏ qua bảng tạm và schema rỗng). Lịch trống đồng nghĩa với chặn và phát lỗi `P6001` (dữ liệu và bảng còn nguyên). Trong khung bảo trì, ghi từng bảng bị xóa ở pha `sql_drop` qua `pg_event_trigger_dropped_objects()`. | Hàm `r6_trong_gio_bao_tri` và event trigger `evt_chan_drop_table` tại `sql_drop` (`06_triggers.sql`) | Trần Văn Tú |

---

## 3. Mục 3 Báo cáo · Thiết kế cơ sở dữ liệu

### 3.1. Sơ đồ thực thể – liên kết (ERD)

```mermaid
erDiagram
    students ||--o{ registrations : "đăng ký (1-N)"
    subjects ||--o{ course_classes : "mở lớp (1-N)"
    course_classes ||--o{ registrations : "tiếp nhận (1-N)"

    students {
        text ma_sv PK "NOT NULL, non-blank"
        text ho_ten "NOT NULL, non-blank"
        boolean hoat_dong "NOT NULL DEFAULT true"
    }

    subjects {
        text ma_hp PK "NOT NULL, non-blank"
        text ten_hp UK "NOT NULL, non-blank"
        integer so_tin_chi "NOT NULL, 1..6"
    }

    course_classes {
        text ma_lop PK "NOT NULL, non-blank"
        text ma_hp FK "NOT NULL"
        integer si_so_toi_da "NOT NULL, > 0"
        boolean mo_dang_ky "NOT NULL DEFAULT true"
    }

    registrations {
        bigint ma_dk PK "IDENTITY"
        text ma_sv FK "NOT NULL"
        text ma_lop FK "NOT NULL (composite)"
        text ma_hp FK "NOT NULL (composite)"
        timestamptz dang_ky_luc "NOT NULL"
        timestamptz huy_luc "NULL nếu còn hiệu lực"
        text ghi_chu
    }

    registration_deletion_log {
        bigint ma_nhat_ky PK "IDENTITY"
        bigint ma_dk "NOT NULL"
        jsonb anh_chup "NOT NULL"
        name nguoi_xoa "NOT NULL"
        timestamptz thoi_diem_xoa "NOT NULL"
    }

    maintenance_windows {
        bigint ma_cua_so PK "IDENTITY"
        timestamptz bat_dau "NOT NULL"
        timestamptz ket_thuc "NOT NULL (> bat_dau)"
        text mo_ta "NOT NULL"
    }

    ddl_audit_log {
        bigint ma_nhat_ky PK "IDENTITY"
        timestamptz thoi_diem "NOT NULL"
        name nguoi_thuc_hien "NOT NULL"
        text command_tag "NOT NULL"
        text pha "NOT NULL"
        text doi_tuong
        text schema_name
        text object_type
        text command
        bigint transaction_id "NOT NULL"
    }
```

> **Ghi chú về 3 bảng độc lập:**
> - `registration_deletion_log` không đặt khóa ngoại tới `registrations(ma_dk)` vì dòng gốc đã bị xóa vật lý khỏi `registrations`; toàn bộ trạng thái trước khi xóa được lưu bất biến trong cột `anh_chup` (`jsonb`).
> - `maintenance_windows` và `ddl_audit_log` là hai bảng quản trị cấp CSDL phục vụ event trigger R5–R6, tách biệt với dữ liệu nghiệp vụ sinh viên.

### 3.2. Lược đồ quan hệ

1. `students(`**`ma_sv`**`, ho_ten, hoat_dong)`
2. `subjects(`**`ma_hp`**`, ten_hp, so_tin_chi)`
3. `course_classes(`**`ma_lop`**`, ma_hp*, si_so_toi_da, mo_dang_ky)` — với `ma_hp` tham chiếu `subjects(ma_hp)`, cặp `(ma_lop, ma_hp)` là khóa ứng viên `UNIQUE`.
4. `registrations(`**`ma_dk`**`, ma_sv*, ma_lop*, ma_hp*, dang_ky_luc, huy_luc, ghi_chu)` — với `ma_sv` tham chiếu `students(ma_sv)` và cặp `(ma_lop, ma_hp)` tham chiếu `course_classes(ma_lop, ma_hp)`.
5. `registration_deletion_log(`**`ma_nhat_ky`**`, ma_dk, anh_chup, nguoi_xoa, thoi_diem_xoa)`
6. `maintenance_windows(`**`ma_cua_so`**`, bat_dau, ket_thuc, mo_ta)`
7. `ddl_audit_log(`**`ma_nhat_ky`**`, thoi_diem, nguoi_thuc_hien, command_tag, pha, doi_tuong, schema_name, object_type, command, transaction_id)`

### 3.3. Chi tiết cấu trúc 7 bảng và ràng buộc toàn vẹn (`src/01_schema.sql`)

#### 1. Bảng `students` (Sinh viên)

| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_sv` | `text` | `PRIMARY KEY`, `CHECK (btrim(ma_sv) <> '')` | Mã sinh viên không rỗng (VD: `SV01`) |
| `ho_ten` | `text` | `NOT NULL`, `CHECK (btrim(ho_ten) <> '')` | Họ tên không được rỗng hoặc toàn khoảng trắng |
| `hoat_dong` | `boolean` | `NOT NULL DEFAULT true` | Trạng thái được phép đăng ký (`false` = bị khóa) |

#### 2. Bảng `subjects` (Học phần)

| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_hp` | `text` | `PRIMARY KEY`, `CHECK (btrim(ma_hp) <> '')` | Mã học phần (VD: `HP01`) |
| `ten_hp` | `text` | `NOT NULL`, `UNIQUE`, `CHECK (btrim(ten_hp) <> '')` | Tên học phần duy nhất, không rỗng |
| `so_tin_chi` | `integer` | `NOT NULL`, `CHECK (so_tin_chi BETWEEN 1 AND 6)` | Số tín chỉ hợp lệ từ 1 đến 6 |

#### 3. Bảng `course_classes` (Lớp học phần)

| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_lop` | `text` | `PRIMARY KEY`, `CHECK (btrim(ma_lop) <> '')` | Mã lớp học phần (VD: `HP01-A`, `HP01-B`) |
| `ma_hp` | `text` | `NOT NULL`, `REFERENCES subjects(ma_hp)` | Học phần mà lớp trực thuộc |
| `si_so_toi_da` | `integer` | `NOT NULL`, `CHECK (si_so_toi_da > 0)` | Sức chứa tối đa của lớp (số nguyên dương) |
| `mo_dang_ky` | `boolean` | `NOT NULL DEFAULT true` | Cờ cho phép nhận đăng ký mới/chuyển vào |

- **Ràng buộc mức bảng:** `UNIQUE (ma_lop, ma_hp)` làm đích cho khóa ngoại ghép từ `registrations`.
- **Chỉ mục:** `idx_course_classes_ma_hp` trên `course_classes(ma_hp)`.

#### 4. Bảng `registrations` (Lượt đăng ký học phần)

| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_dk` | `bigint` | `GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | Mã lượt đăng ký tự tăng |
| `ma_sv` | `text` | `NOT NULL`, `REFERENCES students(ma_sv)` | Sinh viên đăng ký |
| `ma_lop` | `text` | `NOT NULL` | Lớp học phần được chọn |
| `ma_hp` | `text` | `NOT NULL` | Học phần tương ứng với lớp |
| `dang_ky_luc` | `timestamptz` | `NOT NULL DEFAULT clock_timestamp()` | Thời điểm đăng ký |
| `huy_luc` | `timestamptz` | `NULL` mặc định | Thời điểm hủy (`NULL` = đang hiệu lực) |
| `ghi_chu` | `text` | | Ghi chú tùy chọn |

- **Ràng buộc mức bảng:**
  - `FOREIGN KEY (ma_lop, ma_hp) REFERENCES course_classes(ma_lop, ma_hp)`
  - `CHECK (huy_luc IS NULL OR huy_luc >= dang_ky_luc)`
- **Chỉ mục:**
  - `uq_sv_hoc_phan`: `CREATE UNIQUE INDEX uq_sv_hoc_phan ON registrations(ma_sv, ma_hp) WHERE huy_luc IS NULL;`
  - `idx_lop_hieu_luc`: `CREATE INDEX idx_lop_hieu_luc ON registrations(ma_lop) WHERE huy_luc IS NULL;`

#### 5. Bảng `registration_deletion_log` (Nhật ký xóa đăng ký)

| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_nhat_ky` | `bigint` | `GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | Mã dòng nhật ký |
| `ma_dk` | `bigint` | `NOT NULL` | Mã đăng ký cũ đã bị xóa |
| `anh_chup` | `jsonb` | `NOT NULL` | Bản chụp nguyên vẹn dòng `OLD` trước khi xóa |
| `nguoi_xoa` | `name` | `NOT NULL DEFAULT current_user` | Tài khoản PostgreSQL thực hiện lệnh `DELETE` |
| `thoi_diem_xoa` | `timestamptz` | `NOT NULL DEFAULT clock_timestamp()` | Thời điểm xóa |

- **Chỉ mục:** `idx_registration_deletion_log_ma_dk` trên `registration_deletion_log(ma_dk)`.

#### 6. Bảng `maintenance_windows` (Khung giờ bảo trì)

| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_cua_so` | `bigint` | `GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | Mã khung bảo trì |
| `bat_dau` | `timestamptz` | `NOT NULL` | Mốc bắt đầu (bao gồm: `bat_dau <= t`) |
| `ket_thuc` | `timestamptz` | `NOT NULL`, `CONSTRAINT ck_maintenance_windows_thoi_gian CHECK (bat_dau < ket_thuc)` | Mốc kết thúc (không bao gồm: `t < ket_thuc`) |
| `mo_ta` | `text` | `NOT NULL DEFAULT 'Bảo trì định kỳ'` | Mô tả mục đích bảo trì |

- **Chỉ mục:** `idx_maintenance_windows_thoi_gian` trên `maintenance_windows(bat_dau, ket_thuc)`.

#### 7. Bảng `ddl_audit_log` (Nhật ký thay đổi cấu trúc DDL)

| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_nhat_ky` | `bigint` | `GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | Mã dòng nhật ký DDL |
| `thoi_diem` | `timestamptz` | `NOT NULL DEFAULT clock_timestamp()` | Thời điểm ghi nhận |
| `nguoi_thuc_hien` | `name` | `NOT NULL DEFAULT current_user` | Tài khoản thực thi lệnh DDL |
| `command_tag` | `text` | `NOT NULL` | Loại lệnh DDL (`CREATE TABLE`, `ALTER TABLE`, `DROP TABLE`…) |
| `pha` | `text` | `NOT NULL`, `CHECK (pha IN ('ddl_command_end', 'sql_drop'))` | Pha kích hoạt event trigger |
| `doi_tuong` | `text` | | Định danh đối tượng bị tác động |
| `schema_name` | `text` | | Tên schema chứa đối tượng |
| `object_type` | `text` | | Loại đối tượng (`table`, `index`, `schema`…) |
| `command` | `text` | | Câu lệnh SQL do máy chủ nhận (`current_query()`) |
| `transaction_id` | `bigint` | `NOT NULL DEFAULT txid_current()` | Mã giao dịch để gom nhóm các dòng của cùng phiên thử |

- **Chỉ mục:** `idx_ddl_audit_log_thoi_diem` (`thoi_diem DESC`) và `idx_ddl_audit_log_command_tag` (`command_tag`).

### 3.4. Phân tích các thiết kế ràng buộc trọng tâm

1. **Khóa ngoại ghép `(ma_lop, ma_hp)`:** Bảng `registrations` lưu cả `ma_lop` và `ma_hp` để phục vụ chỉ mục duy nhất theo học phần (`uq_sv_hoc_phan`). Nếu chỉ đặt hai khóa ngoại rời `ma_lop -> course_classes` và `ma_hp -> subjects`, dữ liệu có thể bị lệch (ví dụ gán lớp `HP01-A` với học phần `HP02`). Việc đặt `UNIQUE (ma_lop, ma_hp)` ở `course_classes` và `FOREIGN KEY (ma_lop, ma_hp)` ở `registrations` khóa chặt tính nhất quán giữa lớp và học phần ngay ở mức lược đồ.
2. **Chỉ mục duy nhất từng phần (Partial Unique Index) `uq_sv_hoc_phan`:**

```sql
CREATE UNIQUE INDEX uq_sv_hoc_phan
ON registrations(ma_sv, ma_hp)
WHERE huy_luc IS NULL;
```

- Vì sao **cùng học phần `HP01` vẫn mở được hai lớp `HP01-A` và `HP01-B`**, nhưng mỗi sinh viên chỉ giữ **một đăng ký hiệu lực**? Khóa chính của `course_classes` là `ma_lop`, còn `uq_sv_hoc_phan` ràng buộc theo cặp `(ma_sv, ma_hp)` khi `huy_luc IS NULL`. Nếu `SV41` đã đăng ký `HP01-A` rồi đăng ký thêm `HP01-B` (cùng `ma_hp = 'HP01'`), PostgreSQL lập tức từ chối bằng `SQLSTATE 23505` (`unique_violation`).
- Khi `SV41` hủy đăng ký (`huy_luc IS NOT NULL`), dòng cũ rời khỏi phạm vi chỉ mục từng phần nên `SV41` vẫn đăng ký lại môn đó ở lượt sau (`R2-04`) mà không mất lịch sử hủy.
3. **Chỉ mục lọc `idx_lop_hieu_luc`:** Chỉ lập chỉ mục cho các dòng có `huy_luc IS NULL` theo `ma_lop`, giúp phép đếm sĩ số hiện tại trong `kiem_tra_lop`, `fn_so_cho_trong` và các truy vấn Q2, Q3, Q5 chỉ quét các đăng ký còn hiệu lực.

### 3.5. Thiết kế dữ liệu mẫu (`src/02_data.sql`)

Dữ liệu trong [02_data.sql](../src/02_data.sql) được sinh hoàn toàn giả lập bằng `generate_series`, đáp ứng vượt mức chuẩn CLO1 của đề bài (bảng danh mục ≥ 20 dòng, bảng giao dịch ≥ 200 dòng):

- **50 sinh viên (`students`):** `SV01`–`SV49` đang hoạt động (`hoat_dong = true`); `SV50` bị khóa (`hoat_dong = false`).
- **20 học phần (`subjects`):** `HP01`–`HP20` với số tín chỉ từ 1 đến 3 (`HP05`, `HP10`, `HP20` có 2 tín chỉ; `HP15` có 1 tín chỉ; 16 môn còn lại có 3 tín chỉ).
- **40 lớp học phần (`course_classes`):** Mỗi học phần có hai lớp nhóm `A` và `B` (`HP01-A`..`HP20-B`). Ba lớp được cấu hình làm điểm kiểm thử biên: `HP01-A` sức chứa 11, `HP02-A` sức chứa 10, `HP03-B` đóng đăng ký (`mo_dang_ky = false`); 37 lớp còn lại sức chứa 15 và đang mở.
- **200 lượt đăng ký (`registrations`):** Chia `SV01`–`SV40` thành 4 nhóm (mỗi nhóm 10 sinh viên), mỗi nhóm học 5 học phần liên tiếp ở các lớp `A` (`SV01`–`SV10` học `HP01`–`HP05` = 14 tín chỉ; `SV11`–`SV20` học `HP06`–`HP10` = 14 tín chỉ; `SV21`–`SV30` học `HP11`–`HP15` = 13 tín chỉ; `SV31`–`SV40` học `HP16`–`HP20` = 14 tín chỉ). Kết quả: mỗi lớp `A` có đúng 10 sinh viên, mọi lớp `B` có 0 sinh viên, `SV41`–`SV49` chưa đăng ký môn nào.

---

## 4. Mục 4 Báo cáo (phần Hậu) · Cài đặt `kiem_tra_lop` và các Trigger R1

### 4.1. Mục đích, quy tắc liên quan và cơ chế đồng thời

- **Tác giả:** Lê Trung Hậu
- **Đối tượng cài đặt ([src/06_triggers.sql](../src/06_triggers.sql)):**
  - Hàm hỗ trợ `kiem_tra_lop(p_lop text, p_hp text) RETURNS void` (`VOLATILE` mặc định do sử dụng `SELECT ... FOR UPDATE`).
  - Hàm trigger `fn_kiem_tra_dang_ky() RETURNS trigger` và trigger `trg_kiem_tra_dang_ky` (`BEFORE INSERT ON registrations FOR EACH ROW`).
  - Hàm trigger `fn_kiem_tra_si_so_lop() RETURNS trigger` và trigger `trg_kiem_tra_si_so_lop` (`BEFORE UPDATE OF si_so_toi_da ON course_classes FOR EACH ROW`).
- **Quy tắc hiện thực:** Trực tiếp thực thi **R1** (cả chiều thêm đăng ký mới lẫn chiều ngăn hạ sức chứa lớp thấp hơn sĩ số hiện tại); phối hợp với **R2** khi `sp_dang_ky` chèn dòng mới; được trigger `BEFORE UPDATE` (`fn_bao_ve_dang_ky` của Toàn) gọi lại `kiem_tra_lop` để kiểm tra lớp đích trong **R3**.
- **Trình tự kiểm tra khi `INSERT` vào `registrations`:**
  1. Nếu `NEW.ma_sv`, `NEW.ma_lop` hoặc `NEW.ma_hp` là `NULL`, trả ngay `NEW` để ràng buộc `NOT NULL` của bảng phát đúng mã `23502` (`not_null_violation`).
  2. Nếu `NEW.huy_luc IS NOT NULL`, từ chối bằng `23514` — không cho phép tạo mới bản ghi ở trạng thái đã hủy.
  3. Đọc `students.hoat_dong` với khóa **`FOR SHARE`**: nếu không tìm thấy sinh viên thì phát `23503` (`foreign_key_violation`); nếu `hoat_dong = false` thì phát `23514`. Khóa `FOR SHARE` ngăn giao dịch đồng thời khóa tài khoản sinh viên ngay lúc đăng ký đang xử lý.
  4. Gọi `kiem_tra_lop(NEW.ma_lop, NEW.ma_hp)`:
     - Kiểm tra tham số `NULL` (`23502`).
     - Khóa dòng lớp đích bằng **`SELECT ... FROM course_classes WHERE ma_lop = p_lop FOR UPDATE`**. Nếu không có lớp thì phát `23503`.
     - Kiểm tra lớp thuộc đúng học phần (`v_lop.ma_hp IS DISTINCT FROM p_hp` → `23514`), lớp đang mở (`NOT v_lop.mo_dang_ky` → `23514`) và sĩ số hiệu lực `< si_so_toi_da` (`23514`).
- **Trình tự kiểm tra khi `UPDATE si_so_toi_da` trên `course_classes`:**
  1. Trigger gắn `BEFORE UPDATE OF si_so_toi_da`, nên các thao tác chỉ đổi `mo_dang_ky` (đóng/mở lớp) không chạy thừa.
  2. Nếu `NEW.si_so_toi_da IS NULL` hoặc `NEW.si_so_toi_da <= 0`, trả ngay `NEW` để ràng buộc `NOT NULL` (`23502`) và `CHECK (si_so_toi_da > 0)` (`23514`, ca `H07`) của bảng xử lý đúng trách nhiệm.
  3. Đếm số lượt đăng ký đang hiệu lực (`huy_luc IS NULL`) của `OLD.ma_lop`; nếu `NEW.si_so_toi_da < v_da_dk` thì phát lỗi `23514`, không cho làm phát sinh trạng thái lớp vượt sức chứa (`fn_so_cho_trong` âm).
- **Xử lý tranh chấp chỗ cuối ở mức cô lập `READ COMMITTED`:**
  - Giả sử `HP01-A` đang có 10/11 sinh viên (còn đúng 1 chỗ), `SV41` và `SV42` cùng gọi `sp_dang_ky` đồng thời.
  - Phiên của `SV41` chiếm khóa `FOR UPDATE` trên dòng `HP01-A`, đếm thấy `10 < 11`, chèn dòng mới và `COMMIT`.
  - Phiên của `SV42` phải chờ tại lệnh `SELECT ... FOR UPDATE`; ngay khi `SV41` kết thúc, phiên `SV42` đọc lại ảnh mới nhất ở `READ COMMITTED`, đếm thấy `11 >= 11` và bị từ chối bằng `23514` (`Lớp HP01-A đã đủ sĩ số`), đảm bảo không bao giờ vượt sức chứa.
  - Tương tự, khi một phiên chạy `UPDATE course_classes SET si_so_toi_da = ...` đồng thời với một phiên đăng ký mới vào cùng lớp, khóa dòng của `UPDATE` trên `course_classes` tự động tuần tự hóa với `FOR UPDATE` trong `kiem_tra_lop`, ngăn chặn đồng thời hạ sức chứa và nhận thêm sinh viên vượt mức.
  - **Phân biệt hai cơ chế:** Khóa `FOR UPDATE` trong `kiem_tra_lop` chống **hai sinh viên khác nhau cùng lấy chỗ cuối của một lớp** (`23514`), còn chỉ mục duy nhất từng phần `uq_sv_hoc_phan` chống **một sinh viên đăng ký hai lớp cùng một học phần** (`23505`). Thứ tự khóa luôn đi từ `students (FOR SHARE)` đến `course_classes (FOR UPDATE)` nên không gây đảo thứ tự khóa dẫn tới deadlock.

### 4.2. Trích đoạn mã chính ([src/06_triggers.sql](../src/06_triggers.sql))

```sql
-- R1. Khóa dòng lớp trước khi đếm để tuần tự hóa việc nhận chỗ ở READ COMMITTED.
-- Tac gia: Lê Trung Hậu
CREATE FUNCTION kiem_tra_lop(p_lop text, p_hp text) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_lop course_classes%ROWTYPE;
BEGIN
    IF p_lop IS NULL OR p_hp IS NULL THEN
        RAISE EXCEPTION 'Mã lớp và mã học phần không được để trống (NULL)' USING ERRCODE='23502';
    END IF;
    SELECT * INTO v_lop FROM course_classes WHERE ma_lop=p_lop FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không có lớp %',p_lop USING ERRCODE='23503';
    END IF;
    IF v_lop.ma_hp IS DISTINCT FROM p_hp THEN
        RAISE EXCEPTION 'Lớp % không thuộc học phần %',p_lop,p_hp USING ERRCODE='23514';
    END IF;
    IF NOT v_lop.mo_dang_ky THEN
        RAISE EXCEPTION 'Lớp % đã đóng đăng ký',p_lop USING ERRCODE='23514';
    END IF;
    IF (SELECT count(*) FROM registrations WHERE ma_lop=p_lop AND huy_luc IS NULL)
        >= v_lop.si_so_toi_da THEN
        RAISE EXCEPTION 'Lớp % đã đủ sĩ số',p_lop USING ERRCODE='23514';
    END IF;
END $$;

-- Tac gia: Lê Trung Hậu
CREATE FUNCTION fn_kiem_tra_dang_ky() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_hoat_dong boolean;
BEGIN
    IF NEW.ma_sv IS NULL OR NEW.ma_lop IS NULL OR NEW.ma_hp IS NULL THEN
        RETURN NEW; -- Để ràng buộc NOT NULL của bảng registrations phát lỗi 23502.
    END IF;
    IF NEW.huy_luc IS NOT NULL THEN
        RAISE EXCEPTION 'Không được thêm đăng ký ở trạng thái đã hủy' USING ERRCODE='23514';
    END IF;
    SELECT hoat_dong INTO v_hoat_dong FROM students WHERE ma_sv=NEW.ma_sv FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy sinh viên %',NEW.ma_sv USING ERRCODE='23503';
    END IF;
    IF NOT v_hoat_dong THEN
        RAISE EXCEPTION 'Sinh viên % không còn hoạt động',NEW.ma_sv USING ERRCODE='23514';
    END IF;
    PERFORM kiem_tra_lop(NEW.ma_lop,NEW.ma_hp);
    RETURN NEW;
END $$;

-- Tac gia: Lê Trung Hậu
CREATE TRIGGER trg_kiem_tra_dang_ky BEFORE INSERT ON registrations
FOR EACH ROW EXECUTE FUNCTION fn_kiem_tra_dang_ky();

-- R1. Không cho hạ sức chứa lớp xuống dưới số sinh viên đang đăng ký hiệu lực.
-- Khóa dòng UPDATE trên course_classes tự tuần tự hóa với FOR UPDATE trong kiem_tra_lop.
-- Tac gia: Lê Trung Hậu
CREATE FUNCTION fn_kiem_tra_si_so_lop() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_da_dk bigint;
BEGIN
    IF NEW.si_so_toi_da IS NULL OR NEW.si_so_toi_da <= 0 THEN
        RETURN NEW; -- Để ràng buộc NOT NULL (23502) và CHECK (23514) của bảng xử lý.
    END IF;
    SELECT count(*) INTO v_da_dk
    FROM registrations
    WHERE ma_lop = OLD.ma_lop AND huy_luc IS NULL;
    IF NEW.si_so_toi_da < v_da_dk THEN
        RAISE EXCEPTION 'Không thể hạ sĩ số tối đa lớp % xuống % khi đang có % sinh viên đăng ký',
            OLD.ma_lop, NEW.si_so_toi_da, v_da_dk USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;

-- Tac gia: Lê Trung Hậu
CREATE TRIGGER trg_kiem_tra_si_so_lop BEFORE UPDATE OF si_so_toi_da ON course_classes
FOR EACH ROW EXECUTE FUNCTION fn_kiem_tra_si_so_lop();
```

### 4.3. Bảng kiểm thử (`H01`–`H14b`, chạy trên PostgreSQL 18.6)

Tất cả 19 ca được đặt trong [src/07_tests.sql](../src/07_tests.sql), chạy bằng `psql -X -v ON_ERROR_STOP=1` trên cả CSDL dựng mới `course_registration` và CSDL phục hồi `course_registration_restore` ngày 25/12/2026:

| Mã ca | Loại ca / Quy tắc | Câu lệnh kiểm thử chính | Kỳ vọng | Kết quả thực tế (PostgreSQL 18.6) | Giải thích |
| --- | --- | --- | --- | --- | --- |
| `H01` | Dữ liệu mẫu (CLO1) | Đếm số dòng `students`, `subjects`, `course_classes`, `registrations` | 50 SV, 20 HP, 40 lớp, 200 đăng ký | `H01 dữ liệu mẫu PASS` | Đáp ứng tối thiểu danh mục ≥ 20, giao dịch ≥ 200 |
| `H02` | Toàn vẹn sĩ số (R1) | Tìm lớp có số lượt `huy_luc IS NULL` lớn hơn `si_so_toi_da` | Không có lớp nào vượt sức chứa | `H02 sĩ số PASS` | Dữ liệu ban đầu hợp lệ toàn bộ |
| `H03` | Vi phạm (R1 – lớp đầy) | `CALL sp_dang_ky('SV41','HP02-A')` | Bị chặn với `23514` | `H03 lớp đầy PASS [23514] Lớp HP02-A đã đủ sĩ số` | `HP02-A` có 10/10 sinh viên nên `kiem_tra_lop` từ chối |
| `H04` | Vi phạm (R1 – lớp đóng) | `CALL sp_dang_ky('SV41','HP03-B')` | Bị chặn với `23514` | `H04 lớp đóng PASS [23514] Lớp HP03-B đã đóng đăng ký` | `HP03-B` còn 15 ghế nhưng `mo_dang_ky = false` |
| `H05` | Vi phạm (R1 – SV khóa) | `CALL sp_dang_ky('SV50','HP01-B')` | Bị chặn với `23514` | `H05 SV bị khóa PASS [23514] Sinh viên SV50 không còn hoạt động` | `SV50` có `hoat_dong = false`, bị chặn tại `fn_kiem_tra_dang_ky` |
| `H06` | Vi phạm (R1 – lệch môn) | `INSERT INTO registrations(ma_sv,ma_lop,ma_hp) VALUES('SV41','HP01-A','HP02')` | Bị chặn với `23514` | `H06 sai học phần PASS [23514] Lớp HP01-A không thuộc học phần HP02` | Trigger bắt lệch lớp–môn trước cả khóa ngoại ghép |
| `H07` | Vi phạm (CHECK) | `UPDATE course_classes SET si_so_toi_da=0 WHERE ma_lop='HP01-A'` | Bị chặn với `23514` | `H07 sức chứa bằng 0 PASS [23514] ... violates check constraint "course_classes_si_so_toi_da_check"` | Ràng buộc `CHECK (si_so_toi_da > 0)` chặn sức chứa không dương |
| `H08` | **Hợp lệ (R1 – Trigger)** | `INSERT INTO registrations(ma_sv,ma_lop,ma_hp,ghi_chu) VALUES('SV41','HP01-A','HP01','Thử H08 hợp lệ')` (hoàn tác subtransaction sau xác minh) | Chèn thành công, sĩ số `HP01-A` lên 11, sau hoàn tác về lại 10 | `H08 đăng ký hợp lệ (SV41 -> HP01-A) PASS` | Chứng minh trigger cho qua ca hợp lệ (`SV41` hoạt động, `HP01-A` mở và còn 1 chỗ) |
| `H09` | Vi phạm (R1 – đã hủy) | `INSERT INTO registrations(ma_sv,ma_lop,ma_hp,huy_luc) VALUES('SV41','HP01-B','HP01',clock_timestamp())` | Bị chặn với `23514` | `H09 thêm đăng ký đã hủy PASS [23514] Không được thêm đăng ký ở trạng thái đã hủy` | Không cho tạo mới dòng đăng ký đã mang `huy_luc` |
| `H10` | Vi phạm (R1 – FK SV) | `INSERT INTO registrations(ma_sv,ma_lop,ma_hp) VALUES('SV99','HP01-B','HP01')` | Bị chặn với `23503` | `H10 SV không tồn tại PASS [23503] Không tìm thấy sinh viên SV99` | Phân biệt đúng SV không tồn tại (`23503`) với SV bị khóa (`23514`) |
| `H11` | Vi phạm (R1 – FK lớp) | `INSERT INTO registrations(ma_sv,ma_lop,ma_hp) VALUES('SV41','XX','HP01')` | Bị chặn với `23503` | `H11 lớp không tồn tại PASS [23503] Không có lớp XX` | Kiểm tra nhánh `NOT FOUND` trực tiếp trong `kiem_tra_lop` |
| `H12` | Vi phạm (NOT NULL) | `INSERT INTO registrations(ma_sv,ma_lop,ma_hp) VALUES(NULL,'HP01-B','HP01')` | Bị chặn với `23502` | `H12 thiếu mã SV (NOT NULL) PASS [23502] null value in column "ma_sv" ... violates not-null constraint` | Trigger nhường cho ràng buộc `NOT NULL` báo đúng `23502` |
| `H13a` | Vi phạm (CHECK) | `INSERT INTO students(ma_sv,ho_ten) VALUES('SV98','   ')` | Bị chặn với `23514` | `H13a họ tên rỗng PASS [23514] ... violates check constraint "students_ho_ten_check"` | Chặn chuỗi họ tên toàn khoảng trắng |
| `H13b` | Vi phạm (CHECK) | `INSERT INTO subjects(ma_hp,ten_hp,so_tin_chi) VALUES('HP99','Môn thử',0)` | Bị chặn với `23514` | `H13b tín chỉ ngoài 1..6 PASS [23514] ... violates check constraint "subjects_so_tin_chi_check"` | Chặn số tín chỉ nằm ngoài miền `[1, 6]` |
| `H13c` | Vi phạm (CHECK) | `INSERT INTO maintenance_windows(bat_dau,ket_thuc) VALUES('2026-12-25 22:00+07','2026-12-25 22:00+07')` | Bị chặn với `23514` | `H13c cửa sổ bảo trì sai giờ PASS [23514] ... violates check constraint "ck_maintenance_windows_thoi_gian"` | Bảo vệ điều kiện nửa mở `bat_dau < ket_thuc` cho bảng R6 |
| `H13d` | Vi phạm (CHECK) | `UPDATE registrations SET huy_luc = dang_ky_luc - interval '1 minute' WHERE ma_sv='SV01' AND ma_hp='HP01'` | Bị chặn với `23514` | `H13d hủy trước lúc đăng ký PASS [23514] ... violates check constraint "registrations_check"` | Bảo vệ `huy_luc IS NULL OR huy_luc >= dang_ky_luc` trên bảng `registrations` |
| `H13e` | Vi phạm (CHECK) | `INSERT INTO ddl_audit_log(command_tag,pha) VALUES('CREATE TABLE','invalid')` | Bị chặn với `23514` | `H13e pha ddl_audit_log sai PASS [23514] ... violates check constraint "ddl_audit_log_pha_check"` | Chỉ cho phép `pha` thuộc `('ddl_command_end', 'sql_drop')` |
| `H14a` | **Hợp lệ (R1 – Trigger UPDATE lớp)** | `UPDATE course_classes SET si_so_toi_da=10 WHERE ma_lop='HP01-A'` (sau đó trả về `11` sau `H14b`) | Cho phép cập nhật `si_so_toi_da = 10` vì lớp đang có đúng 10 sinh viên | `H14a hạ sĩ số tối đa bằng sĩ số hiện tại (HP01-A -> 10) PASS` | Trigger `trg_kiem_tra_si_so_lop` cho phép hạ sức chứa đúng bằng sĩ số hiện tại |
| `H14b` | Vi phạm (R1 – Trigger UPDATE lớp) | `UPDATE course_classes SET si_so_toi_da=9 WHERE ma_lop='HP01-A'` | Bị chặn với `23514` | `H14b hạ sĩ số tối đa dưới sĩ số hiện tại (HP01-A -> 9) PASS [23514] Không thể hạ sĩ số tối đa lớp HP01-A xuống 9 khi đang có 10 sinh viên đăng ký` | Chặn hạ sức chứa thấp hơn số người đang đăng ký; sau ca thử trả `HP01-A` về `11` để không ảnh hưởng `T03`, `R2-01` |

> **Đối chiếu thêm cho chỉ mục duy nhất từng phần `uq_sv_hoc_phan` (R2):** Trong cùng [src/07_tests.sql](../src/07_tests.sql), ca `R2-02` xác nhận chặn một sinh viên đăng ký hai lớp cùng học phần (`[23505] Sinh viên SV41 đã đăng ký học phần HP01`) và ca `R2-04` xác nhận cho phép đăng ký lại học phần đó sau khi hủy (`PASS`).

---

## 5. Kịch bản Demo (0:00–0:30) và câu hỏi vấn đáp cá nhân

### 5.1. Phần trình bày Demo (mốc 0:00–0:30 theo [HuongDanDemo.md](../demo/HuongDanDemo.md))

Trong [Demo.sql](../demo/Demo.sql), Hậu mở đầu bằng truy vấn đối chiếu hai lớp của học phần `HP01`:

```sql
SELECT ma_lop, si_so_toi_da, fn_so_cho_trong(ma_lop) AS con_lai
FROM course_classes
WHERE ma_hp = 'HP01';
```

- **Kết quả quan sát:** `HP01-A` (`si_so_toi_da = 11`, `con_lai = 1`), `HP01-B` (`si_so_toi_da = 15`, `con_lai = 15`).
- **Ý chính cần nêu:** `HP01` là một học phần (3 tín chỉ) nhưng có hai lớp học phần `HP01-A` và `HP01-B`. Mỗi sinh viên chỉ được giữ tối đa 1 đăng ký hiệu lực cho `HP01` (nhờ `uq_sv_hoc_phan`), còn `HP01-A` chỉ còn 1 chỗ nên lượt đăng ký tiếp theo của `SV41` sẽ lấy chỗ cuối và khiến `SV42` bị trigger `trg_kiem_tra_dang_ky` từ chối.

### 5.2. Gợi ý trả lời vấn đáp (Tiêu chí 8)

1. **Hai sinh viên cùng tranh 1 chỗ cuối ở `HP01-A` thì điều gì xảy ra?**
   `kiem_tra_lop` chạy `SELECT ... FROM course_classes WHERE ma_lop = p_lop FOR UPDATE` trước khi đếm. Ở mức `READ COMMITTED`, phiên thứ hai phải chờ phiên thứ nhất `COMMIT` rồi mới đếm lại và bị chặn bằng `23514`. Khác với trường hợp **một** sinh viên đăng ký 2 lớp cùng môn (`HP01-A` và `HP01-B`), vốn do partial unique index `uq_sv_hoc_phan` chặn với `23505`.
2. **Vì sao `registrations` phải lưu thêm cột `ma_hp` dù đã có `ma_lop`?**
   Vì PostgreSQL không cho đặt biểu thức truy vấn bảng khác bên trong `CREATE UNIQUE INDEX`. Lưu `ma_hp` ngay trên `registrations` cho phép tạo `uq_sv_hoc_phan(ma_sv, ma_hp) WHERE huy_luc IS NULL`, còn khóa ngoại ghép `(ma_lop, ma_hp) -> course_classes(ma_lop, ma_hp)` đảm bảo `ma_hp` không bao giờ lệch với lớp.
3. **Phân biệt `HP02-A` với `HP03-B`?**
   `HP02-A` đang mở (`mo_dang_ky = true`) nhưng đã hết chỗ (`10/10`) → lỗi `Lớp HP02-A đã đủ sĩ số`. `HP03-B` còn 15 ghế vật lý nhưng đã đóng (`mo_dang_ky = false`) → lỗi `Lớp HP03-B đã đóng đăng ký` và không được cộng vào `cho_con_mo` của `HP03`.
4. **Tại sao cần kiểm tra `NEW.ma_sv IS NULL` ở đầu `fn_kiem_tra_dang_ky`?**
   Trong PostgreSQL, trigger `BEFORE INSERT` chạy trước khi kiểm tra ràng buộc `NOT NULL` trên cột. Nếu không trả `NEW` sớm, `SELECT ... WHERE ma_sv = NULL` sẽ trả `NOT FOUND` và phát sai mã lỗi `23503` thay vì `23502` (`not_null_violation`).
5. **Nếu giảng viên yêu cầu sửa nhanh: giới hạn mỗi sinh viên tối đa 18 tín chỉ khi đăng ký thì sửa ở đâu?**
   Bổ sung kiểm tra ngay trong `fn_kiem_tra_dang_ky()` sau khi khóa dòng `students` bằng `FOR SHARE` (để tránh 2 phiên của cùng 1 sinh viên vượt trần tín chỉ): cộng tổng `so_tin_chi` các môn đang hiệu lực của `NEW.ma_sv` với `so_tin_chi` của `NEW.ma_hp`; nếu `> 18` thì `RAISE EXCEPTION ... USING ERRCODE = '23514'`.
6. **Vì sao `trg_kiem_tra_si_so_lop` dùng `BEFORE UPDATE OF si_so_toi_da` và bỏ qua `NEW.si_so_toi_da <= 0` hoặc `NULL`?**
   Gắn `OF si_so_toi_da` để việc đóng/mở lớp (`mo_dang_ky`) không phải đếm lại `registrations`. Trả `NEW` sớm khi `NULL` hoặc `<= 0` để ràng buộc `NOT NULL` (`23502`) và `CHECK (si_so_toi_da > 0)` (`23514` ở ca `H07`) vẫn làm đúng vai trò, còn trigger tập trung kiểm tra quy tắc nghiệp vụ so sánh với sĩ số đang đăng ký.

---

## 6. Nhật ký làm việc cá nhân và tài liệu tham khảo

### 6.1. Nhật ký công việc (Lê Trung Hậu · MSSV: 3120224052)

| Ngày | Nội dung thực hiện | Minh chứng |
| --- | --- | --- |
| 22–24/12/2026 | Xây dựng lược đồ ban đầu, dữ liệu mẫu, trigger `BEFORE INSERT` R1 (bổ sung kiểm tra `NULL`, khóa `FOR SHARE`) và tài liệu bàn giao phiên bản 1 | Commit `53afe89`, `93baef2`, `306fb35` trên nhánh `hau` |
| 25/12/2026 | Rà soát lược đồ và dữ liệu mẫu sau khi chuyển đề tài sang **Đăng ký học phần sinh viên**; bổ sung `CHECK (btrim(...) <> '')` và chỉ mục phụ trong `01_schema.sql`; hoàn thiện xử lý `NULL` và phân biệt lỗi `23503`/`23514` trong `06_triggers.sql`; mở rộng ca thử `H08`–`H13e` trong `07_tests.sql`; hoàn thiện nháp báo cáo Mục 2, 3, 4 | Commit `7fc24ad` trên nhánh `hau` |
| 25/12/2026 | Đồng bộ nhánh `hau` với `main` (`791c7e5`); bổ sung trigger `BEFORE UPDATE OF si_so_toi_da` `trg_kiem_tra_si_so_lop` trên `course_classes` chặn hạ sức chứa dưới sĩ số hiện tại (`23514`); thêm 2 ca `H14a`–`H14b` trong `07_tests.sql`; kiểm chứng 56/56 ca trên PostgreSQL 18.6 (dựng mới và sau `pg_restore`), `Demo.sql` và 9/9 ca `lab/tu`; cập nhật `BanGiao_Hau.md` (R1, R6 gồm `DROP SCHEMA CASCADE`/`DROP OWNED`, bảng kiểm thử `H01`–`H14b`) | [06_triggers.sql](../src/06_triggers.sql), [07_tests.sql](../src/07_tests.sql), tài liệu này |

### 6.2. Tài liệu tham khảo PostgreSQL 18

- PostgreSQL 18 Documentation — [5.5. Constraints](https://www.postgresql.org/docs/18/ddl-constraints.html) (khóa chính, khóa ngoại ghép, `NOT NULL`, `CHECK`)
- PostgreSQL 18 Documentation — [11.8. Partial Indexes](https://www.postgresql.org/docs/18/indexes-partial.html) (chỉ mục duy nhất từng phần `WHERE huy_luc IS NULL`)
- PostgreSQL 18 Documentation — [13.2. Transaction Isolation](https://www.postgresql.org/docs/18/transaction-iso.html) và [13.3. Explicit Locking](https://www.postgresql.org/docs/18/explicit-locking.html) (`READ COMMITTED`, `FOR UPDATE`, `FOR SHARE`)
- PostgreSQL 18 Documentation — [41.10. Trigger Functions](https://www.postgresql.org/docs/18/plpgsql-trigger.html) và [CREATE TRIGGER](https://www.postgresql.org/docs/18/sql-createtrigger.html)
