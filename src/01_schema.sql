-- DT24 | Lược đồ cơ sở dữ liệu
-- Phụ trách: Hậu.
-- Phối hợp: Tú và Uy duyệt cấu trúc bảng maintenance_windows, ddl_audit_log
-- trước khi triển khai hai event trigger.
-- Đầu vào: ERD và quy tắc R1–R6 trong kế hoạch DT24.

-- TODO (Hậu): Tạo 7 bảng dưới đây theo tên đã chốt và thứ tự phụ thuộc khóa ngoại:
--   borrowers, equipment_categories, equipment, loans,
--   loan_deletion_log, maintenance_windows, ddl_audit_log.
-- TODO (Hậu): Lưu ma_thiet_bi và thoi_diem_tra ngay trên loans.
-- Mỗi phiếu cho một thiết bị. Chốt PK, FK, NOT NULL, UNIQUE và CHECK
-- phù hợp. Dùng chỉ mục duy nhất có điều kiện để một thiết bị vật lý
-- có tối đa một phiếu chưa trả (R1).
-- TODO (Hậu, Tú, Uy): Chốt kiểu timestamptz cho bat_dau, ket_thuc,
-- ràng buộc bat_dau < ket_thuc và các cột nhật ký DDL (R5–R6).
-- TODO (Hậu): Thiết kế nhật ký xóa phiếu lưu mã phiếu và ảnh chụp
-- OLD, để còn truy được lịch sử sau khi dòng nguồn bị xóa (R4).

-- Bàn giao: ERD, danh sách bảng/cột/kiểu/khóa và script dựng được
-- lược đồ từ CSDL trống. Báo cả nhóm khi đổi tên hoặc kiểu cột đã chốt.
