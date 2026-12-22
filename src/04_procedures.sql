-- DT24 | Thủ tục mượn, gia hạn và trả thiết bị
-- Phụ trách: Toàn.
-- Đầu vào: 01_schema.sql và các quy tắc R1–R3. Chạy thử CALL sau 06_triggers.sql.

-- TODO (Toàn): Viết sp_lap_phieu_muon nhận mã người mượn và một mã
-- thiết bị. Dùng tham số IN cho đầu vào, INOUT hoặc OUT cho mã phiếu,
-- và giá trị mặc định cho số ngày mượn. Kiểm tra bằng IF, tính hạn trả
-- bằng biến cục bộ, dùng RAISE EXCEPTION và khối EXCEPTION để trả lỗi rõ
-- ràng. Từ chối nếu thiết bị không hợp lệ hoặc đang được mượn.
-- TODO (Toàn): Viết sp_gia_han_phieu, từ chối nếu phiếu đã trả.
-- TODO (Toàn): Viết sp_tra_thiet_bi, từ chối lần trả lặp cho cùng phiếu.
-- Dùng FOREACH để xử lý danh sách mã phiếu cần trả. Thử với một mã
-- trước, sau đó hai mã để minh họa vòng lặp. Mỗi phiếu vẫn có một thiết bị.
-- TODO (Toàn): Chốt và gửi chữ ký CALL, tham số trả về và lỗi dự kiến
-- cho Uy để ghép test. Ghi chú thích tác giả ngay trên mỗi lệnh CREATE.

-- Bàn giao: 3 thủ tục, ví dụ CALL, ít nhất 1 ca hợp lệ và 1 ca vi phạm
-- cho mỗi thủ tục. Ca lập phiếu lỗi phải kiểm tra không phát sinh phiếu mới.
