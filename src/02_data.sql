-- DT24 | Dữ liệu mẫu
-- Dữ liệu có mã cố định để các phần truy vấn, thủ tục và kiểm thử dùng chung.

INSERT INTO borrowers (ma_nguoi_muon, ho_ten, email, so_dien_thoai) VALUES
('NM01', 'Nguyễn Minh An', 'nm01@example.edu.vn', '0900000001'),
('NM02', 'Trần Bình Minh', 'nm02@example.edu.vn', '0900000002'),
('NM03', 'Lê Thu Hà', 'nm03@example.edu.vn', '0900000003'),
('NM04', 'Phạm Quốc Huy', 'nm04@example.edu.vn', '0900000004'),
('NM05', 'Võ Ngọc Lan', 'nm05@example.edu.vn', '0900000005'),
('NM06', 'Đặng Hoàng Nam', 'nm06@example.edu.vn', '0900000006'),
('NM07', 'Bùi Thanh Tâm', 'nm07@example.edu.vn', '0900000007'),
('NM08', 'Đỗ Gia Bảo', 'nm08@example.edu.vn', '0900000008'),
('NM09', 'Hoàng Mỹ Linh', 'nm09@example.edu.vn', '0900000009'),
('NM10', 'Ngô Đức Long', 'nm10@example.edu.vn', '0900000010');

INSERT INTO equipment_categories (ma_nhom, ten_nhom, mo_ta) VALUES
('NH01', 'Máy chiếu', 'Máy chiếu phục vụ bài giảng'),
('NH02', 'Micro', 'Micro và thiết bị âm thanh'),
('NH03', 'Máy tính', 'Máy tính xách tay và máy trạm'),
('NH04', 'Thiết bị mạng', 'Bộ phát và thiết bị mạng'),
('NH05', 'Phụ kiện', 'Cáp, bộ chuyển đổi và phụ kiện');

INSERT INTO equipment (ma_thiet_bi, ma_nhom, ten_thiet_bi, tinh_trang, ngay_nhap, ghi_chu)
SELECT 'TB' || lpad(n::text, 2, '0'),
       'NH' || lpad((((n - 1) % 5) + 1)::text, 2, '0'),
       CASE WHEN n = 1 THEN 'Máy chiếu TB01' ELSE 'Thiết bị TB' || lpad(n::text, 2, '0') END,
       CASE WHEN n = 2 THEN 'ngung_su_dung' WHEN n = 3 THEN 'bao_tri' ELSE 'dang_su_dung' END,
       DATE '2023-01-01' + n,
       CASE WHEN n = 1 THEN 'Thiết bị mẫu đang hoạt động' WHEN n = 2 THEN 'Thiết bị mẫu đã ngừng sử dụng' END
FROM generate_series(1, 25) AS g(n);

-- 200 phiếu lịch sử; 195 đã trả và 5 đang mở. TB01 (phiếu 196) còn mở
-- để thử R1; TB02 ngừng sử dụng và TB03 bảo trì không có phiếu mở.
INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra, ghi_chu)
SELECT 'NM' || lpad((CASE WHEN n >= 196 THEN n - 195 ELSE ((n - 1) % 10) + 1 END)::text, 2, '0'),
       'TB' || lpad((CASE WHEN n = 196 THEN 1 WHEN n >= 197 THEN n - 193 ELSE ((n - 1) % 25) + 1 END)::text, 2, '0'),
       t.muon,
       t.muon + interval '7 days',
       CASE WHEN n BETWEEN 196 AND 200 THEN NULL ELSE t.muon + interval '3 days' END,
       CASE WHEN n BETWEEN 196 AND 200 THEN 'Phiếu mẫu đang mượn' ELSE 'Dữ liệu mẫu lịch sử' END
FROM generate_series(1, 200) AS g(n)
CROSS JOIN LATERAL (
    SELECT timestamptz '2024-01-01 08:00:00+07' + ((n - 1) / 25) * interval '10 days'
           + ((n - 1) % 25) * interval '1 hour'
           -- Phiếu 196–200 dùng lại máy của đợt cuối, sau khi đã trả đủ 3 ngày.
           + CASE WHEN n >= 196 THEN interval '10 days' ELSE interval '0' END AS muon
) AS t;

-- Dữ liệu đối chiếu cho các thành viên:
-- NM01 là người mượn mẫu. TB01 đang hoạt động và đang được giữ bởi phiếu 196.
-- TB02 đã ngừng sử dụng; TB03 đang bảo trì. TB08 là thiết bị hoạt động, rảnh.
-- Phiếu 1..195 đã trả; phiếu 196..200 còn mở trên TB01, TB04..TB07.
-- Hạn các phiếu mở sau ngày mượn 7 ngày.
-- Dùng các mã NM01, TB01 (đang bận - phiếu 196), TB02 (ngừng sử dụng) và TB08 (rảnh) khi kiểm tra trigger và thủ tục mượn–trả.
-- Lưu ý cho Toàn/Trang: TB01 hiện đang bận ở phiếu 196; dùng TB08..TB25 để lập phiếu mới hoặc trả phiếu 196 trước khi mượn lại TB01.
