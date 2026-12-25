# DT24 – Tài liệu bàn giao & Nháp báo cáo (Lê Trung Hậu)

Tài liệu tổng hợp phần bàn giao lược đồ, dữ liệu mẫu, sơ đồ ERD và nội dung báo cáo thuộc trách nhiệm của **Lê Trung Hậu** (mục 2, mục 3 và phần trigger `trg_kiem_tra_cap_thiet_bi` ở mục 4 theo [PhanCong.md](PhanCong.md)).

---

## 1. Thông tin bàn giao nhanh cho các thành viên

- **Các tệp đã hoàn thiện:** [01_schema.sql](../src/01_schema.sql), [02_data.sql](../src/02_data.sql), phần `trg_kiem_tra_cap_thiet_bi` trong [06_triggers.sql](../src/06_triggers.sql) và các ca thử `H-R1-01`..`H-R1-04` trong [07_tests.sql](../src/07_tests.sql).
- **Cách nhận biết phiếu chưa trả (đang mở):** `loans.thoi_diem_tra IS NULL`.
- **Cách nhận biết thiết bị được phép cho mượn:** `equipment.tinh_trang = 'dang_su_dung'` và không có dòng nào trong `loans` có cùng `ma_thiet_bi` với `thoi_diem_tra IS NULL`.
- **Mã dữ liệu mẫu đối chiếu (dùng chung cho Toàn, Trang, Uy):**

| Đối tượng | Mã mẫu | Trạng thái trong `02_data.sql` | Ghi chú sử dụng |
| --- | --- | --- | --- |
| Người mượn | `NM01`..`NM10` | `dang_hoat_dong = true` | `NM01` (Nguyễn Minh An) là người mượn mẫu |
| Nhóm thiết bị | `NH01`..`NH05` | 5 nhóm (`Máy chiếu`, `Micro`, `Máy tính`, `Thiết bị mạng`, `Phụ kiện`) | `TB01` thuộc `NH01` |
| Thiết bị đang bận | `TB01` (phiếu `196`), `TB04`..`TB07` (phiếu `197`..`200`) | `dang_su_dung`, có phiếu `thoi_diem_tra IS NULL` | Dùng để thử ca mượn trùng (`23505`), gia hạn, trả máy và tra phiếu quá hạn |
| Thiết bị ngừng sử dụng | `TB02` | `ngung_su_dung`, không có phiếu mở | Dùng để thử ca vi phạm trigger `trg_kiem_tra_cap_thiet_bi` (`23514`) |
| Thiết bị bảo trì | `TB03` | `bao_tri`, không có phiếu mở | Cũng bị chặn bởi `trg_kiem_tra_cap_thiet_bi` (`23514`) |
| Thiết bị hoạt động và rảnh | `TB08`..`TB25` | `dang_su_dung`, không có phiếu mở | Dùng cho Toàn thử `CALL sp_lap_phieu_muon` lập phiếu mới (hoặc trả phiếu `196` trước rồi mượn lại `TB01`) |
| Số lượng bản ghi | 10 người, 5 nhóm, 25 thiết bị, 200 phiếu | 195 phiếu đã trả (`1`..`195`), 5 phiếu đang mở (`196`..`200`) | Đáp ứng yêu cầu tối thiểu ≥ 20 thiết bị và ≥ 200 phiếu |

- **Hai bảng quản trị gửi Tú và Uy:**
  - `maintenance_windows(ma_cua_so, bat_dau, ket_thuc, mo_ta)` dùng `timestamptz`, ràng buộc `bat_dau < ket_thuc`.
  - `ddl_audit_log(ma_nhat_ky, thoi_diem, nguoi_thuc_hien, command_tag, pha, doi_tuong, schema_name, object_type, command, transaction_id)` với `pha IN ('ddl_command_end', 'sql_drop')`.

---

## 2. Nháp Báo cáo – Mục 2: Phân tích nghiệp vụ và quy tắc R1–R6

### 2.1. Mô tả bài toán

Phòng thực hành cần quản lý hoạt động mượn–trả thiết bị (máy chiếu, micro, máy tính, thiết bị mạng, phụ kiện) trên PostgreSQL 18. Hệ thống cần trả lời nhanh: ai đang giữ thiết bị nào, hạn trả là khi nào, thiết bị nào còn rảnh và phiếu nào đã quá hạn.

Song song với nghiệp vụ mượn–trả, đề tài DT24 tập trung giải quyết bài toán **kiểm soát thay đổi cấu trúc (DDL)** trên cơ sở dữ liệu: tự động ghi nhận tài khoản, thời điểm, loại lệnh và đối tượng bị tác động khi có thay đổi cấu trúc, đồng thời tự động chặn lệnh `DROP TABLE` ngoài khung giờ bảo trì để bảo vệ dữ liệu nghiệp vụ.

### 2.2. Các quy tắc nghiệp vụ (R1–R6)

| Mã quy tắc | Tên quy tắc | Nội dung kiểm soát | Cơ chế cài đặt |
| --- | --- | --- | --- |
| **R1** | Cấp thiết bị | Chỉ cho mượn thiết bị có `tinh_trang = 'dang_su_dung'`. Mỗi thiết bị vật lý có tối đa một phiếu chưa trả (`thoi_diem_tra IS NULL`). | Trigger `BEFORE INSERT` (`trg_kiem_tra_cap_thiet_bi`) + Partial unique index `uq_loans_thiet_bi_dang_muon` |
| **R2** | Lập phiếu mượn | Thủ tục `CALL` nhận mã người mượn, mã thiết bị và số ngày mượn mặc định, trả mã phiếu. Nếu thiết bị không hợp lệ hoặc đang bận thì báo lỗi và không tạo phiếu dở dang. | Thủ tục `sp_lap_phieu_muon` + các ràng buộc R1 |
| **R3** | Gia hạn và trả thiết bị | Chỉ gia hạn và ghi nhận trả khi phiếu đang mở. Không được đổi thiết bị trên phiếu đã lập hoặc sửa phiếu đã trả quay về trạng thái chưa trả. | Thủ tục `sp_gia_han_phieu`, `sp_tra_thiet_bi` + Trigger `BEFORE UPDATE` (`trg_bao_ve_phieu_muon`) |
| **R4** | Xóa phiếu và lưu vết | Chỉ cho phép xóa phiếu đã trả và phải lưu bản chụp dòng cũ (`OLD`) vào `loan_deletion_log`. Nếu phiếu còn đang mượn thì báo lỗi để hủy thao tác xóa. | Trigger `AFTER DELETE` (`trg_nhat_ky_xoa_phieu`) |
| **R5** | Nhật ký thay đổi cấu trúc (DDL) | Ghi lại thời điểm, người thực hiện, `command_tag`, pha và định danh đối tượng của các lệnh DDL hỗ trợ vào `ddl_audit_log`. | Event trigger `evt_ghi_nhat_ky_ddl` tại `ddl_command_end` |
| **R6** | Chặn `DROP TABLE` ngoài giờ bảo trì | Chỉ cho phép `DROP TABLE` khi thời điểm thực thi nằm trong ít nhất một cửa sổ `[bat_dau, ket_thuc)` của `maintenance_windows`. Ngoài khung giờ thì phát lỗi hủy lệnh, bảng và dữ liệu còn nguyên. | Event trigger `evt_chan_drop_table` tại `sql_drop` |

---

## 3. Nháp Báo cáo – Mục 3: Thiết kế CSDL (ERD, Lược đồ quan hệ và Ràng buộc)

### 3.1. Sơ đồ ERD

```mermaid
erDiagram
    borrowers ||--o{ loans : "mượn (1-N)"
    equipment_categories ||--o{ equipment : "phân loại (1-N)"
    equipment ||--o{ loans : "được mượn (1-N)"

    borrowers {
        text ma_nguoi_muon PK
        text ho_ten "NOT NULL"
        text email UK
        text so_dien_thoai
        timestamptz ngay_tao "NOT NULL"
        boolean dang_hoat_dong "NOT NULL"
    }

    equipment_categories {
        text ma_nhom PK
        text ten_nhom UK "NOT NULL"
        text mo_ta
    }

    equipment {
        text ma_thiet_bi PK
        text ma_nhom FK "NOT NULL"
        text ten_thiet_bi "NOT NULL"
        text tinh_trang "NOT NULL"
        date ngay_nhap "NOT NULL"
        text ghi_chu
    }

    loans {
        bigint ma_phieu PK
        text ma_nguoi_muon FK "NOT NULL"
        text ma_thiet_bi FK "NOT NULL"
        timestamptz thoi_diem_muon "NOT NULL"
        timestamptz han_tra "NOT NULL"
        timestamptz thoi_diem_tra "NULL nếu đang mượn"
        text ghi_chu
    }

    loan_deletion_log {
        bigint ma_nhat_ky PK
        bigint ma_phieu "NOT NULL"
        jsonb anh_chup "NOT NULL"
        name nguoi_xoa "NOT NULL"
        timestamptz thoi_diem_xoa "NOT NULL"
    }

    maintenance_windows {
        bigint ma_cua_so PK
        timestamptz bat_dau "NOT NULL"
        timestamptz ket_thuc "NOT NULL"
        text mo_ta "NOT NULL"
    }

    ddl_audit_log {
        bigint ma_nhat_ky PK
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

> Lưu ý: `loan_deletion_log` không đặt khóa ngoại trực tiếp đến `loans(ma_phieu)` vì dòng tương ứng trong `loans` đã bị xóa sau khi ghi nhật ký; toàn bộ dữ liệu gốc được bảo toàn trong cột `anh_chup` (`jsonb`). Hai bảng `maintenance_windows` và `ddl_audit_log` là bảng quản trị phục vụ event trigger (R5, R6).

### 3.2. Chi tiết 7 bảng, cột, kiểu dữ liệu và ràng buộc

#### 1. Bảng `borrowers` (Người mượn)
| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_nguoi_muon` | `text` | `PRIMARY KEY` | Mã người mượn (VD: `NM01`) |
| `ho_ten` | `text` | `NOT NULL`, `CHECK (btrim(ho_ten) <> '')` | Họ tên không được rỗng/toàn khoảng trắng |
| `email` | `text` | `UNIQUE` | Email liên hệ duy nhất |
| `so_dien_thoai` | `text` | | Số điện thoại |
| `ngay_tao` | `timestamptz` | `NOT NULL DEFAULT clock_timestamp()` | Thời điểm tạo hồ sơ |
| `dang_hoat_dong` | `boolean` | `NOT NULL DEFAULT true` | Trạng thái hoạt động |

#### 2. Bảng `equipment_categories` (Nhóm thiết bị)
| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_nhom` | `text` | `PRIMARY KEY` | Mã nhóm (VD: `NH01`) |
| `ten_nhom` | `text` | `NOT NULL`, `UNIQUE`, `CHECK (btrim(ten_nhom) <> '')` | Tên nhóm duy nhất, không rỗng |
| `mo_ta` | `text` | | Mô tả nhóm thiết bị |

#### 3. Bảng `equipment` (Thiết bị)
| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_thiet_bi` | `text` | `PRIMARY KEY` | Mã thiết bị vật lý (VD: `TB01`) |
| `ma_nhom` | `text` | `NOT NULL`, `REFERENCES equipment_categories(ma_nhom) ON UPDATE CASCADE ON DELETE RESTRICT` | Thuộc nhóm thiết bị |
| `ten_thiet_bi` | `text` | `NOT NULL`, `CHECK (btrim(ten_thiet_bi) <> '')` | Tên thiết bị |
| `tinh_trang` | `text` | `NOT NULL DEFAULT 'dang_su_dung'`, `CHECK (tinh_trang IN ('dang_su_dung', 'ngung_su_dung', 'bao_tri'))` | Tình trạng sử dụng |
| `ngay_nhap` | `date` | `NOT NULL DEFAULT CURRENT_DATE` | Ngày nhập kho |
| `ghi_chu` | `text` | | Ghi chú |

- **Chỉ mục:** `idx_equipment_ma_nhom` trên `equipment(ma_nhom)`.

#### 4. Bảng `loans` (Phiếu mượn)
| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_phieu` | `bigint` | `GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | Mã phiếu tự tăng |
| `ma_nguoi_muon` | `text` | `NOT NULL`, `REFERENCES borrowers(ma_nguoi_muon) ON UPDATE CASCADE ON DELETE RESTRICT` | Người mượn |
| `ma_thiet_bi` | `text` | `NOT NULL`, `REFERENCES equipment(ma_thiet_bi) ON UPDATE CASCADE ON DELETE RESTRICT` | Thiết bị được mượn |
| `thoi_diem_muon` | `timestamptz` | `NOT NULL DEFAULT clock_timestamp()` | Thời điểm lập phiếu |
| `han_tra` | `timestamptz` | `NOT NULL`, `CHECK (han_tra > thoi_diem_muon)` | Hạn trả phải sau thời điểm mượn |
| `thoi_diem_tra` | `timestamptz` | `CHECK (thoi_diem_tra IS NULL OR thoi_diem_tra >= thoi_diem_muon)` | Thời điểm trả thực tế (`NULL` = đang mượn) |
| `ghi_chu` | `text` | | Ghi chú |

- **Chỉ mục:**
  - `uq_loans_thiet_bi_dang_muon`: `CREATE UNIQUE INDEX ... ON loans(ma_thiet_bi) WHERE thoi_diem_tra IS NULL;`
  - `idx_loans_nguoi_muon` trên `loans(ma_nguoi_muon)`.
  - `idx_loans_han_tra_mo` trên `loans(han_tra) WHERE thoi_diem_tra IS NULL`.

#### 5. Bảng `loan_deletion_log` (Nhật ký xóa phiếu)
| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_nhat_ky` | `bigint` | `GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | Mã bản ghi nhật ký |
| `ma_phieu` | `bigint` | `NOT NULL` | Mã phiếu bị xóa |
| `anh_chup` | `jsonb` | `NOT NULL` | Bản chụp dòng `OLD` trước khi xóa |
| `nguoi_xoa` | `name` | `NOT NULL DEFAULT current_user` | Tài khoản thực hiện xóa |
| `thoi_diem_xoa` | `timestamptz` | `NOT NULL DEFAULT clock_timestamp()` | Thời điểm xóa |

- **Chỉ mục:** `idx_loan_deletion_log_ma_phieu` trên `loan_deletion_log(ma_phieu)`.

#### 6. Bảng `maintenance_windows` (Khung giờ bảo trì)
| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_cua_so` | `bigint` | `GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | Mã cửa sổ bảo trì |
| `bat_dau` | `timestamptz` | `NOT NULL` | Thời điểm bắt đầu (bao gồm) |
| `ket_thuc` | `timestamptz` | `NOT NULL`, `CHECK (bat_dau < ket_thuc)` | Thời điểm kết thúc (không bao gồm) |
| `mo_ta` | `text` | `NOT NULL DEFAULT 'Bảo trì định kỳ'` | Mô tả |

- **Chỉ mục:** `idx_maintenance_windows_thoi_gian` trên `maintenance_windows(bat_dau, ket_thuc)`.

#### 7. Bảng `ddl_audit_log` (Nhật ký thay đổi cấu trúc DDL)
| Cột | Kiểu dữ liệu | Ràng buộc | Ý nghĩa |
| --- | --- | --- | --- |
| `ma_nhat_ky` | `bigint` | `GENERATED ALWAYS AS IDENTITY PRIMARY KEY` | Mã bản ghi nhật ký |
| `thoi_diem` | `timestamptz` | `NOT NULL DEFAULT clock_timestamp()` | Thời điểm ghi |
| `nguoi_thuc_hien` | `name` | `NOT NULL DEFAULT current_user` | Tài khoản chạy DDL |
| `command_tag` | `text` | `NOT NULL` | Loại lệnh DDL (VD: `CREATE TABLE`, `ALTER TABLE`, `DROP TABLE`) |
| `pha` | `text` | `NOT NULL`, `CHECK (pha IN ('ddl_command_end', 'sql_drop'))` | Pha kích hoạt event trigger |
| `doi_tuong` | `text` | | Định danh đối tượng bị tác động |
| `schema_name` | `text` | | Schema của đối tượng |
| `object_type` | `text` | | Loại đối tượng (`table`, `index`, ...) |
| `command` | `text` | | Chi tiết lệnh nếu có |
| `transaction_id` | `bigint` | `NOT NULL DEFAULT txid_current()` | Mã giao dịch giúp nhóm nhiều dòng từ cùng một lệnh |

- **Chỉ mục:** `idx_ddl_audit_log_thoi_diem` (`thoi_diem DESC`) và `idx_ddl_audit_log_command_tag` (`command_tag`).

### 3.3. Giải thích thiết kế chỉ mục duy nhất từng phần (Partial Unique Index)

Để thực thi quy tắc **R1** (*mỗi thiết bị có tối đa một phiếu chưa trả*), nhóm không đặt `UNIQUE(ma_thiet_bi)` trên toàn bảng `loans` vì một thiết bị phải được mượn–trả nhiều lần theo lịch sử. Thay vào đó, nhóm dùng chỉ mục duy nhất có điều kiện:

```sql
CREATE UNIQUE INDEX uq_loans_thiet_bi_dang_muon
ON loans(ma_thiet_bi)
WHERE thoi_diem_tra IS NULL;
```

- Khi phiếu đã trả (`thoi_diem_tra IS NOT NULL`), dòng đó không nằm trong chỉ mục nên cùng `ma_thiet_bi` có thể xuất hiện ở nhiều phiếu lịch sử.
- Khi phiếu chưa trả (`thoi_diem_tra IS NULL`), chỉ mục chỉ cho phép tồn tại duy nhất một dòng cho mỗi `ma_thiet_bi`; mọi lượt `INSERT` trùng thiết bị đang bận đều bị PostgreSQL chặn ở mức CSDL với mã lỗi `23505` (`unique_violation`), kể cả khi có hai giao dịch đồng thời.

---

## 4. Nháp Báo cáo – Mục 4: Cài đặt Trigger `trg_kiem_tra_cap_thiet_bi`

- **Tác giả:** Lê Trung Hậu
- **Quy tắc liên quan:** R1 – Cấp thiết bị (phân biệt thiết bị còn hoạt động với thiết bị đã ngừng sử dụng / đang bảo trì).
- **Thời điểm & sự kiện:** `BEFORE INSERT ON loans FOR EACH ROW`.
- **Mục đích:** Trước khi chèn một phiếu mượn mới vào `loans`, trigger tra cứu `equipment.tinh_trang` của `NEW.ma_thiet_bi`. Nếu không tìm thấy thiết bị, phát lỗi `23503`; nếu `tinh_trang <> 'dang_su_dung'` (`ngung_su_dung` hoặc `bao_tri`), phát lỗi `23514` (`check_violation`) để hủy thao tác chèn.

### Trích đoạn mã chính ([src/06_triggers.sql](../src/06_triggers.sql))

```sql
-- Tac gia: Lê Trung Hậu
CREATE OR REPLACE FUNCTION trg_kiem_tra_cap_thiet_bi_fn()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_tinh_trang equipment.tinh_trang%TYPE;
BEGIN
    SELECT e.tinh_trang
      INTO v_tinh_trang
      FROM equipment AS e
     WHERE e.ma_thiet_bi = NEW.ma_thiet_bi;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy thiết bị %', NEW.ma_thiet_bi
            USING ERRCODE = '23503';
    END IF;

    IF v_tinh_trang <> 'dang_su_dung' THEN
        RAISE EXCEPTION 'Thiết bị % không được phép cho mượn (tình trạng: %)',
            NEW.ma_thiet_bi, v_tinh_trang
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

-- Tac gia: Lê Trung Hậu
CREATE TRIGGER trg_kiem_tra_cap_thiet_bi
BEFORE INSERT ON loans
FOR EACH ROW
EXECUTE FUNCTION trg_kiem_tra_cap_thiet_bi_fn();
```

### Bảng ca kiểm thử ([src/07_tests.sql](../src/07_tests.sql))

| Mã ca | Quy tắc | Loại ca | Kịch bản kiểm thử | Kỳ vọng |
| --- | --- | --- | --- | --- |
| `H-R1-01` | R1 / Seed | Kiểm tra dữ liệu | Đếm số lượng `equipment`, `loans` và kiểm tra phiếu `196` nối `NM01` với `TB01` (`thoi_diem_tra IS NULL`). | ≥ 20 thiết bị (25), ≥ 200 phiếu (200), phiếu `196` khớp `NM01`/`TB01`. |
| `H-R1-02` | R1 | Hợp lệ | `INSERT` phiếu mượn cho `NM01` mượn `TB08` (`dang_su_dung` và rảnh), sau đó xóa phiếu thử đã đánh dấu trả. | Chèn thành công, đọc lại thấy phiếu của `TB08`, dọn sạch sau khi thử. |
| `H-R1-03` | R1 | Vi phạm (Trigger) | `INSERT` phiếu mượn cho `TB02` (`ngung_su_dung`). | Bị chặn với `SQLSTATE 23514` (`check_violation`), số phiếu của `TB02` không đổi. |
| `H-R1-04` | R1 | Vi phạm (Unique Index) | `INSERT` phiếu mượn cho `TB01` khi phiếu `196` chưa trả. | Bị chặn với `SQLSTATE 23505` (`unique_violation`), số phiếu của `TB01` không đổi. |

> **Lưu ý khi chạy thử thực tế:** Chạy tuần tự `01_schema.sql` → `02_data.sql` → `06_triggers.sql` → `07_tests.sql` trên CSDL trống bằng `psql -v ON_ERROR_STOP=1` và ghi nhận dòng `NOTICE ... PASS` vào cột Thực tế của báo cáo cuối kỳ.
