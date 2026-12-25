-- Lê Trung Hậu | Dữ liệu giả lập, không dùng thông tin cá nhân thật.
-- 50 sinh viên: SV01–SV49 đang hoạt động, SV50 bị khóa để kiểm thử R1.
INSERT INTO students
SELECT 'SV'||lpad(i::text,2,'0'), 'Sinh viên '||i, i<>50
FROM generate_series(1,50) AS s(i);

INSERT INTO subjects VALUES
('HP01','Hệ quản trị cơ sở dữ liệu',3), ('HP02','Lập trình Java',3),
('HP03','Mạng máy tính',3), ('HP04','Toán rời rạc',3),
('HP05','Tiếng Anh',2), ('HP06','Cấu trúc dữ liệu',3),
('HP07','Thiết kế web',3), ('HP08','Hệ điều hành',3),
('HP09','Đại số tuyến tính',3), ('HP10','Kỹ năng giao tiếp',2),
('HP11','Trí tuệ nhân tạo',3), ('HP12','Phân tích hệ thống',3),
('HP13','Xác suất thống kê',3), ('HP14','Kiến trúc máy tính',3),
('HP15','Giáo dục thể chất',1), ('HP16','Công nghệ phần mềm',3),
('HP17','Khai phá dữ liệu',3), ('HP18','Lập trình di động',3),
('HP19','Kiểm thử phần mềm',3), ('HP20','Đồ án cơ sở',2);

-- 40 lớp (A/B cho 20 học phần): HP01-A còn 1 chỗ (10/11), HP02-A đầy (10/10), HP03-B đóng.
INSERT INTO course_classes
SELECT ma_hp||'-'||nhom, ma_hp,
       CASE WHEN nhom='A' AND ma_hp='HP01' THEN 11
            WHEN nhom='A' AND ma_hp='HP02' THEN 10 ELSE 15 END,
       NOT (ma_hp='HP03' AND nhom='B')
FROM subjects CROSS JOIN (VALUES ('A'),('B')) AS lop(nhom);

-- 4 nhóm, mỗi nhóm 10 sinh viên học 5 môn. Mỗi lớp A có 10 người.
INSERT INTO registrations(ma_sv,ma_lop,ma_hp,dang_ky_luc)
SELECT 'SV'||lpad(i::text,2,'0'), hp||'-A', hp, TIMESTAMPTZ '2026-09-01 08:00+07'
FROM generate_series(1,40) AS s(i)
CROSS JOIN generate_series(1,5) AS m(j)
CROSS JOIN LATERAL (SELECT 'HP'||lpad((((i-1)/10)*5+j)::text,2,'0') AS hp) x
ORDER BY i,j;
