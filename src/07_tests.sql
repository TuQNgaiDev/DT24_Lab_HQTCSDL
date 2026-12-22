-- DT24 | Ca kiểm thử và kịch bản demo
-- Phụ trách tổng hợp: Uy. Mỗi thành viên cung cấp ca cho phần mình.
-- Đầu vào: 01_schema.sql đến 06_triggers.sql đã chạy xong trên CSDL thử.

-- Mẫu ghi ca: Mã ca | Quy tắc R | Tác giả | Lệnh SQL | Kỳ vọng | Thực tế
-- Mục tiêu: ≥ 22 ca cho 3 thủ tục, 3 hàm, 3 trigger bảng và 2 event trigger.
-- Mỗi đối tượng có ít nhất một ca hợp lệ và một ca vi phạm.
-- TODO (Toàn): Kiểm tra 3 CALL và trigger cập nhật, gồm mượn thiết bị
-- đang bận, gia hạn phiếu đã trả và trả thiết bị hai lần.
-- TODO (Trang): Kiểm tra 3 hàm, đối chiếu truy vấn, view và kết quả refresh.
-- TODO (Uy): Kiểm tra trigger xóa và event trigger ghi log. Dùng schema/bảng
-- thử riêng để đối chiếu ít nhất 10 lệnh DDL thành công
-- (đề xuất 4 CREATE TABLE, 4 ALTER TABLE và 2 DROP TABLE). Đếm câu lệnh,
-- đối chiếu riêng từng câu với các dòng nhật ký mà nó sinh ra.
-- TODO (Tú, Uy): Tạo cửa sổ bảo trì dựa trên giờ CSDL. Thử DROP TABLE
-- trên drop_test_table trong giờ và ngoài giờ. Xác nhận bảng còn dữ liệu
-- ở ca bị chặn.
-- Thử DDL lỗi hoặc DDL rồi ROLLBACK để đối chiếu hành vi nhật ký.
-- TODO (Uy): Bắt đúng lỗi dự kiến ở các ca vi phạm để chạy tiếp.
-- Khi nhận lỗi khác hoặc kết quả sai kỳ vọng, báo thất bại.
-- TODO (Uy): Lưu kết quả sao lưu và phục hồi theo README.md.
-- TODO (Tú, Uy): Nộp bảng so sánh event trigger với trigger trên bảng
-- trong mục trọng tâm của báo cáo. Dùng kết quả chạy thật để minh họa.

-- Bàn giao: Kịch bản chạy lại được, kết quả thực tế và nhật ký DDL
-- đối chiếu từng ca. Chỉ dùng các bảng thử cho kịch bản DROP.

-- ================================================================
-- HẬU | R1: dữ liệu seed và trigger BEFORE INSERT cấp thiết bị
-- Chạy sau 01_schema.sql, 02_data.sql và phần trigger Hậu trong 06.
-- Các khối DO tự RAISE EXCEPTION nếu kết quả không đúng kỳ vọng.
-- ================================================================

-- H-R1-01: số lượng seed, thiết bị mẫu và phiếu nối đúng người/máy.
DO $$
DECLARE
    v_thiet_bi integer;
    v_phieu integer;
BEGIN
    SELECT count(*) INTO v_thiet_bi FROM equipment;
    SELECT count(*) INTO v_phieu FROM loans;
    IF v_thiet_bi < 20 OR v_phieu < 200 THEN
        RAISE EXCEPTION 'Seed không đủ: % thiết bị, % phiếu', v_thiet_bi, v_phieu;
    END IF;
    IF NOT EXISTS (
        SELECT 1
          FROM loans l
          JOIN borrowers b ON b.ma_nguoi_muon = l.ma_nguoi_muon
          JOIN equipment e ON e.ma_thiet_bi = l.ma_thiet_bi
         WHERE l.ma_phieu = 196 AND b.ma_nguoi_muon = 'NM01'
           AND e.ma_thiet_bi = 'TB01' AND l.thoi_diem_tra IS NULL
    ) THEN
        RAISE EXCEPTION 'Phiếu mẫu 196 không nối NM01 với TB01 như kỳ vọng';
    END IF;
    RAISE NOTICE 'H-R1-01 PASS: % thiết bị, % phiếu; phiếu 196 là NM01/TB01', v_thiet_bi, v_phieu;
END;
$$;

-- H-R1-02: TB08 đang hoạt động và rảnh, thêm phiếu hợp lệ thành công.
-- Phiếu được đánh dấu đã trả ngay để không chiếm trạng thái máy sau ca thử.
DO $$
DECLARE
    v_ma_phieu bigint;
    v_muon timestamptz := clock_timestamp() - interval '2 days';
BEGIN
    INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra, ghi_chu)
    VALUES ('NM01', 'TB08', v_muon, v_muon + interval '1 day', v_muon + interval '1 day', 'Test H-R1-02')
    RETURNING ma_phieu INTO v_ma_phieu;
    IF NOT EXISTS (SELECT 1 FROM loans WHERE ma_phieu = v_ma_phieu AND ma_thiet_bi = 'TB08') THEN
        RAISE EXCEPTION 'H-R1-02: phiếu hợp lệ không được lưu';
    END IF;
    DELETE FROM loans WHERE ma_phieu = v_ma_phieu;
    RAISE NOTICE 'H-R1-02 PASS: thiết bị TB08 được cấp; phiếu thử % đã dọn', v_ma_phieu;
END;
$$;

-- H-R1-03: TB02 ngừng sử dụng; trigger phải chặn trước khi ghi phiếu.
DO $$
DECLARE
    v_dem_truoc bigint;
    v_dem_sau bigint;
    v_muon timestamptz := clock_timestamp();
BEGIN
    SELECT count(*) INTO v_dem_truoc FROM loans WHERE ma_thiet_bi = 'TB02';
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM01', 'TB02', v_muon, v_muon + interval '1 day');
        RAISE EXCEPTION 'H-R1-03 FAIL: trigger đã cho mượn TB02';
    EXCEPTION WHEN check_violation THEN
        NULL; -- SQLSTATE 23514 là lỗi dự kiến từ trigger Hậu.
    END;
    SELECT count(*) INTO v_dem_sau FROM loans WHERE ma_thiet_bi = 'TB02';
    IF v_dem_sau <> v_dem_truoc THEN
        RAISE EXCEPTION 'H-R1-03 FAIL: số phiếu TB02 đổi từ % sang %', v_dem_truoc, v_dem_sau;
    END IF;
    RAISE NOTICE 'H-R1-03 PASS: TB02 bị từ chối (23514), số phiếu không đổi: %', v_dem_sau;
END;
$$;

-- H-R1-04: TB01 đang có phiếu 196 chưa trả; chỉ mục duy nhất chặn lượt mượn trùng.
DO $$
DECLARE
    v_dem_truoc bigint;
    v_dem_sau bigint;
    v_muon timestamptz := clock_timestamp();
BEGIN
    SELECT count(*) INTO v_dem_truoc FROM loans WHERE ma_thiet_bi = 'TB01';
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM02', 'TB01', v_muon, v_muon + interval '1 day');
        RAISE EXCEPTION 'H-R1-04 FAIL: thiết bị đang bận lại được cấp';
    EXCEPTION WHEN unique_violation THEN
        NULL; -- SQLSTATE 23505 là lỗi dự kiến từ chỉ mục một phiếu mở.
    END;
    SELECT count(*) INTO v_dem_sau FROM loans WHERE ma_thiet_bi = 'TB01';
    IF v_dem_sau <> v_dem_truoc THEN
        RAISE EXCEPTION 'H-R1-04 FAIL: số phiếu TB01 đổi từ % sang %', v_dem_truoc, v_dem_sau;
    END IF;
    RAISE NOTICE 'H-R1-04 PASS: TB01 đang bận bị từ chối (23505), số phiếu không đổi: %', v_dem_sau;
END;
$$;
