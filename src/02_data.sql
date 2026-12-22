-- DT24 | Dữ liệu mẫu
-- Phụ trách: Hậu.
-- Đầu vào: Lược đồ từ 01_schema.sql.

-- TODO (Hậu): Thử trước với 1 người, 1 nhóm và 2 thiết bị.
-- Khi đã chạy thử nghiệp vụ, sinh ít nhất 20 thiết bị và 200 phiếu.
-- Có thể dùng generate_series và chèn bản ghi cha trước bản ghi con.
-- TODO (Hậu): Chuẩn bị dữ liệu cho thiết bị đang sử dụng, ngừng sử dụng,
-- đang được mượn, đã trả và phiếu quá hạn. Tất cả dữ liệu seed phải
-- thỏa khóa ngoại và chỉ mục giới hạn một lượt mượn đang mở cho mỗi thiết bị.
-- TODO (Hậu): Gửi Trang, Toàn và Uy mã các bản ghi dùng để đối chiếu.
-- Ca thử cửa sổ bảo trì động được tạo riêng trong 07_tests.sql.

-- Bàn giao: Script seed và kết quả kiểm tra số thiết bị, số phiếu,
-- một vài mã mẫu dùng chung.
