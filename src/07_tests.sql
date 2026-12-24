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

-- H-R1-02: TB08 đang hoạt động và rảnh, thêm phiếu đang mở (thoi_diem_tra IS NULL) thành công.
-- Kiểm tra phiếu nối đúng người mượn/thiết bị rồi hoàn tác subtransaction để giữ nguyên dữ liệu
-- mẫu và không tạo bản ghi rác trong loan_deletion_log khi có trigger AFTER DELETE.
DO $$
DECLARE
    v_ma_phieu bigint;
    v_ho_ten borrowers.ho_ten%TYPE;
    v_ten_tb equipment.ten_thiet_bi%TYPE;
    v_muon timestamptz := clock_timestamp();
BEGIN
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra, ghi_chu)
        VALUES ('NM01', 'TB08', v_muon, v_muon + interval '3 days', NULL, 'Test H-R1-02')
        RETURNING ma_phieu INTO v_ma_phieu;

        SELECT b.ho_ten, e.ten_thiet_bi
          INTO v_ho_ten, v_ten_tb
          FROM loans l
          JOIN borrowers b ON b.ma_nguoi_muon = l.ma_nguoi_muon
          JOIN equipment e ON e.ma_thiet_bi = l.ma_thiet_bi
         WHERE l.ma_phieu = v_ma_phieu
           AND l.thoi_diem_tra IS NULL;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'H-R1-02 FAIL: phiếu hợp lệ không được lưu hoặc không nối đúng người/máy';
        END IF;

        RAISE EXCEPTION '__H_R1_02_ROLLBACK__' USING ERRCODE = 'P0001';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> '__H_R1_02_ROLLBACK__' THEN
            RAISE;
        END IF;
    END;

    IF EXISTS (SELECT 1 FROM loans WHERE ma_phieu = v_ma_phieu) THEN
        RAISE EXCEPTION 'H-R1-02 FAIL: phiếu thử % chưa được hoàn tác', v_ma_phieu;
    END IF;
    RAISE NOTICE 'H-R1-02 PASS: thiết bị TB08 được cấp mở cho % (%), phiếu thử % đã hoàn tác sạch',
        v_ho_ten, v_ten_tb, v_ma_phieu;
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

-- H-R1-05: TB03 đang bảo trì; trigger phải chặn trước khi ghi phiếu (23514).
DO $$
DECLARE
    v_dem_truoc bigint;
    v_dem_sau bigint;
    v_muon timestamptz := clock_timestamp();
BEGIN
    SELECT count(*) INTO v_dem_truoc FROM loans WHERE ma_thiet_bi = 'TB03';
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM01', 'TB03', v_muon, v_muon + interval '1 day');
        RAISE EXCEPTION 'H-R1-05 FAIL: trigger đã cho mượn TB03 đang bảo trì';
    EXCEPTION WHEN check_violation THEN
        NULL; -- SQLSTATE 23514 là lỗi dự kiến từ trigger Hậu.
    END;
    SELECT count(*) INTO v_dem_sau FROM loans WHERE ma_thiet_bi = 'TB03';
    IF v_dem_sau <> v_dem_truoc THEN
        RAISE EXCEPTION 'H-R1-05 FAIL: số phiếu TB03 đổi từ % sang %', v_dem_truoc, v_dem_sau;
    END IF;
    RAISE NOTICE 'H-R1-05 PASS: TB03 bảo trì bị từ chối (23514), số phiếu không đổi: %', v_dem_sau;
END;
$$;

-- H-R1-06: Thiết bị không tồn tại (TB99); trigger phát lỗi 23503 và không tạo phiếu.
DO $$
DECLARE
    v_dem_truoc bigint;
    v_dem_sau bigint;
    v_muon timestamptz := clock_timestamp();
BEGIN
    SELECT count(*) INTO v_dem_truoc FROM loans;
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM01', 'TB99', v_muon, v_muon + interval '1 day');
        RAISE EXCEPTION 'H-R1-06 FAIL: cho mượn thiết bị không tồn tại TB99';
    EXCEPTION WHEN foreign_key_violation THEN
        NULL; -- SQLSTATE 23503 là lỗi dự kiến từ trigger Hậu.
    END;
    SELECT count(*) INTO v_dem_sau FROM loans;
    IF v_dem_sau <> v_dem_truoc THEN
        RAISE EXCEPTION 'H-R1-06 FAIL: tổng số phiếu đổi từ % sang %', v_dem_truoc, v_dem_sau;
    END IF;
    RAISE NOTICE 'H-R1-06 PASS: thiết bị TB99 không tồn tại bị từ chối (23503), tổng phiếu không đổi: %', v_dem_sau;
END;
$$;

-- H-CK-01: Kiểm tra ràng buộc CHECK trên loans và maintenance_windows (01_schema.sql).
DO $$
DECLARE
    v_muon timestamptz := clock_timestamp();
BEGIN
    -- han_tra <= thoi_diem_muon vi phạm ck_loans_han_tra
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra)
        VALUES ('NM01', 'TB08', v_muon, v_muon);
        RAISE EXCEPTION 'H-CK-01 FAIL: không chặn han_tra <= thoi_diem_muon';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    -- thoi_diem_tra < thoi_diem_muon vi phạm ck_loans_thoi_diem_tra
    BEGIN
        INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra)
        VALUES ('NM01', 'TB08', v_muon, v_muon + interval '1 day', v_muon - interval '1 hour');
        RAISE EXCEPTION 'H-CK-01 FAIL: không chặn thoi_diem_tra < thoi_diem_muon';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    -- bat_dau >= ket_thuc vi phạm ck_maintenance_windows_thoi_gian
    BEGIN
        INSERT INTO maintenance_windows (bat_dau, ket_thuc, mo_ta)
        VALUES (v_muon, v_muon, 'Cửa sổ sai');
        RAISE EXCEPTION 'H-CK-01 FAIL: không chặn bat_dau >= ket_thuc';
    EXCEPTION WHEN check_violation THEN
        NULL;
    END;

    RAISE NOTICE 'H-CK-01 PASS: các ràng buộc CHECK trên loans và maintenance_windows hoạt động đúng (23514)';
END;
$$;

-- ================================================================
-- TRANG | Hàm nghiệp vụ (05), truy vấn và khung nhìn (03)
-- Chạy sau 01, 02, 03, 05. Mỗi khối tự RAISE EXCEPTION nếu sai kỳ vọng.
-- ================================================================

-- T-F1-01 | fn_so_ngay_qua_han | hợp lệ: hạn 15/12, kiểm tra 17/12, chưa trả => 2
DO $$
BEGIN
    IF fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-17') <> 2 THEN
        RAISE EXCEPTION 'T-F1-01 FAIL';
    END IF;
    RAISE NOTICE 'T-F1-01 PASS: quá hạn 2 ngày';
END;
$$;

-- T-F1-02 | biên: đúng hạn => 0; chưa tới hạn => 0; trả muộn 3 ngày => 3
DO $$
BEGIN
    IF fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-15') <> 0
       OR fn_so_ngay_qua_han(DATE '2025-12-15', NULL, DATE '2025-12-10') <> 0
       OR fn_so_ngay_qua_han(DATE '2025-12-15', DATE '2025-12-18', NULL) <> 3 THEN
        RAISE EXCEPTION 'T-F1-02 FAIL';
    END IF;
    RAISE NOTICE 'T-F1-02 PASS: các ca biên 0, 0, 3';
END;
$$;

-- T-F1-03 | vi phạm: hạn trả NULL phải báo 22004
DO $$
BEGIN
    BEGIN
        PERFORM fn_so_ngay_qua_han(NULL, NULL, DATE '2025-12-17');
        RAISE EXCEPTION 'T-F1-03 FAIL: không báo lỗi';
    EXCEPTION WHEN null_value_not_allowed THEN
        RAISE NOTICE 'T-F1-03 PASS: hạn NULL bị từ chối (22004)';
    END;
END;
$$;

-- T-F2-01 | fn_ds_phieu_qua_han | hợp lệ: 5 phiếu mở đều quá hạn, đối chiếu với 03 (Q5)
DO $$
DECLARE
    v_ham integer;
    v_q5 integer;
BEGIN
    SELECT count(*) INTO v_ham FROM fn_ds_phieu_qua_han();
    SELECT count(*) INTO v_q5 FROM loans WHERE thoi_diem_tra IS NULL AND han_tra < now();
    IF v_ham <> 5 OR v_ham <> v_q5 THEN
        RAISE EXCEPTION 'T-F2-01 FAIL: hàm % dòng, truy vấn đối chiếu % dòng', v_ham, v_q5;
    END IF;
    RAISE NOTICE 'T-F2-01 PASS: 5 phiếu quá hạn';
END;
$$;

-- T-F2-02 | ngày rất xa trong quá khứ => rỗng; ngày NULL => lỗi 22004
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM fn_ds_phieu_qua_han(DATE '2000-01-01')) THEN
        RAISE EXCEPTION 'T-F2-02 FAIL: danh sách phải rỗng';
    END IF;
    BEGIN
        PERFORM * FROM fn_ds_phieu_qua_han(NULL);
        RAISE EXCEPTION 'T-F2-02 FAIL: ngày NULL không báo lỗi';
    EXCEPTION WHEN null_value_not_allowed THEN
        RAISE NOTICE 'T-F2-02 PASS: rỗng khi ngày cũ, NULL bị từ chối (22004)';
    END;
END;
$$;

-- T-F3-01 | fn_thong_ke_nhom_thiet_bi | hợp lệ: tổng 200 lượt, 5 đang mượn, 5 nhóm
DO $$
DECLARE
    v_nhom integer;
    v_luot bigint;
    v_dang bigint;
    v_mv bigint;
BEGIN
    SELECT count(*), sum(so_luot_muon), sum(so_dang_muon)
      INTO v_nhom, v_luot, v_dang
      FROM fn_thong_ke_nhom_thiet_bi(DATE '2000-01-01', DATE '2100-01-01');
    SELECT sum(so_luot_muon) INTO v_mv FROM mv_luot_muon_theo_nhom;
    IF v_nhom <> 5 OR v_luot <> 200 OR v_dang <> 5 OR v_luot <> v_mv THEN
        RAISE EXCEPTION 'T-F3-01 FAIL: % nhóm, % lượt, % đang mượn, mv=%',
            v_nhom, v_luot, v_dang, v_mv;
    END IF;
    RAISE NOTICE 'T-F3-01 PASS: 5 nhóm, 200 lượt, 5 đang mượn, khớp materialized view';
END;
$$;

-- T-F3-02 | khoảng không có phiếu => 5 nhóm toàn 0; ngày đầu > ngày cuối => 22023
DO $$
DECLARE
    v_tong bigint;
BEGIN
    SELECT sum(so_luot_muon) INTO v_tong
      FROM fn_thong_ke_nhom_thiet_bi(DATE '2090-01-01', DATE '2100-01-01');
    IF v_tong <> 0 THEN
        RAISE EXCEPTION 'T-F3-02 FAIL: tổng phải bằng 0, nhận %', v_tong;
    END IF;
    BEGIN
        PERFORM * FROM fn_thong_ke_nhom_thiet_bi(DATE '2025-01-01', DATE '2024-01-01');
        RAISE EXCEPTION 'T-F3-02 FAIL: khoảng ngày ngược không báo lỗi';
    EXCEPTION WHEN invalid_parameter_value THEN
        RAISE NOTICE 'T-F3-02 PASS: khoảng rỗng cho 0, khoảng ngược bị từ chối (22023)';
    END;
END;
$$;

-- T-V-01 | v_phieu_muon_chi_tiet: 200 dòng, 5 dòng 'Đang mượn'
DO $$
DECLARE
    v_tong integer;
    v_mo integer;
BEGIN
    SELECT count(*), count(*) FILTER (WHERE trang_thai = 'Đang mượn')
      INTO v_tong, v_mo FROM v_phieu_muon_chi_tiet;
    IF v_tong <> 200 OR v_mo <> 5 THEN
        RAISE EXCEPTION 'T-V-01 FAIL: % dòng, % đang mượn', v_tong, v_mo;
    END IF;
    RAISE NOTICE 'T-V-01 PASS: view 200 dòng, 5 đang mượn';
END;
$$;

-- T-MV-01 | materialized view chỉ đổi sau REFRESH (200 -> 200 -> 201), rồi dọn dữ liệu thử
DO $$
DECLARE
    v_truoc bigint;
    v_chua bigint;
    v_sau bigint;
    v_ma_phieu bigint;
BEGIN
    SELECT sum(so_luot_muon) INTO v_truoc FROM mv_luot_muon_theo_nhom;
    INSERT INTO loans (ma_nguoi_muon, ma_thiet_bi, thoi_diem_muon, han_tra, thoi_diem_tra, ghi_chu)
    VALUES ('NM06', 'TB08', now() - interval '2 days', now() - interval '1 day',
            now() - interval '1 day', 'Test T-MV-01')
    RETURNING ma_phieu INTO v_ma_phieu;
    SELECT sum(so_luot_muon) INTO v_chua FROM mv_luot_muon_theo_nhom;
    REFRESH MATERIALIZED VIEW mv_luot_muon_theo_nhom;
    SELECT sum(so_luot_muon) INTO v_sau FROM mv_luot_muon_theo_nhom;
    DELETE FROM loans WHERE ma_phieu = v_ma_phieu;
    REFRESH MATERIALIZED VIEW mv_luot_muon_theo_nhom;
    IF v_truoc <> 200 OR v_chua <> 200 OR v_sau <> 201 THEN
        RAISE EXCEPTION 'T-MV-01 FAIL: % -> % -> %', v_truoc, v_chua, v_sau;
    END IF;
    RAISE NOTICE 'T-MV-01 PASS: 200 -> 200 -> 201, đã dọn và refresh lại';
END;
$$;
