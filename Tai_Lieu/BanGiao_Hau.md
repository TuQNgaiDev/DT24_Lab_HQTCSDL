# Lê Trung Hậu · Lược đồ đăng ký học phần

Nguồn chính là [01_schema.sql](../src/01_schema.sql) và [02_data.sql](../src/02_data.sql). Mô hình dùng một học kỳ.

## Sơ đồ quan hệ

```mermaid
erDiagram
    students ||--o{ registrations : "đăng ký"
    subjects ||--o{ course_classes : "mở lớp"
    course_classes ||--o{ registrations : "tiếp nhận"
    students {
        text ma_sv PK
        text ho_ten
        boolean hoat_dong
    }
    subjects {
        text ma_hp PK
        text ten_hp
        integer so_tin_chi
    }
    course_classes {
        text ma_lop PK
        text ma_hp FK
        integer si_so_toi_da
        boolean mo_dang_ky
    }
    registrations {
        bigint ma_dk PK
        text ma_sv FK
        text ma_lop FK
        text ma_hp FK
        timestamptz dang_ky_luc
        timestamptz huy_luc
        text ghi_chu
    }
    registration_deletion_log {
        bigint ma_nhat_ky PK
        bigint ma_dk
        jsonb anh_chup
        name nguoi_xoa
        timestamptz thoi_diem_xoa
    }
    maintenance_windows {
        bigint ma_cua_so PK
        timestamptz bat_dau
        timestamptz ket_thuc
        text mo_ta
    }
    ddl_audit_log {
        bigint ma_nhat_ky PK
        timestamptz thoi_diem
        name nguoi_thuc_hien
        text command_tag
        text pha
        text doi_tuong
        text schema_name
        text object_type
        text command
        bigint transaction_id
    }
```

## Ràng buộc đáng chú ý

- Khóa ngoại ghép `(ma_lop, ma_hp)` đảm bảo lớp đúng môn. Ví dụ HP01-A không thể đi kèm HP02. Mã môn lưu trong đăng ký để đặt chỉ mục duy nhất cho `(ma_sv, ma_hp)` khi `huy_luc IS NULL`.
- Một sinh viên có thể đăng ký lại sau khi hủy. Chỉ lượt còn hiệu lực được tính sĩ số. Số tín chỉ từ 1 đến 6, sức chứa dương, thời điểm hủy không trước thời điểm đăng ký.
- `kiem_tra_lop` khóa dòng lớp bằng FOR UPDATE trước khi đếm tại mức cô lập mặc định READ COMMITTED. Lượt tiếp theo chờ lượt trước kết thúc rồi kiểm tra chỗ còn lại.
- Bảng lưu bản chụp giữ mã cũ không có khóa ngoại tới dòng đã xóa. Hai bảng quản trị độc lập với dữ liệu sinh viên.

## Kiểm tra dữ liệu đầu buổi

| Mã | Kết quả dự kiến |
| --- | --- |
| SV01–SV40 | 5 học phần mỗi sinh viên, tổng cộng 200 lượt |
| SV41–SV49 | Đang hoạt động, chưa đăng ký |
| SV50 | Không được đăng ký |
| HP01-A | 10/11 sinh viên, còn 1 chỗ |
| HP01-B | 0/15, lớp đích khi chuyển |
| HP02-A | 10/10, dùng thử lớp đầy |
| HP03-B | Còn ghế nhưng đã đóng |

Mở [07_tests.sql](../src/07_tests.sql) để xem H01–H07. Nếu giảng viên hỏi hai người cùng tranh một chỗ, giải thích bước khóa lớp và đếm lại, sau đó phân biệt với chỉ mục chống một người đăng ký trùng môn.
