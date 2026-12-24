-- DT24 | Trigger nghiệp vụ và event trigger
-- Phụ trách tích hợp: Tú. Viết hàm xử lý trước CREATE TRIGGER tương ứng.
-- Đầu vào: Các bảng từ 01_schema.sql. Cài 3 trigger bảng trước 2 event trigger.
-- Mỗi tác giả đặt dòng "-- Tac gia: <họ tên>" ngay trên CREATE của mình.

-- Tac gia: Trung Hậu
CREATE OR REPLACE FUNCTION trg_kiem_tra_cap_thiet_bi_fn()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_tinh_trang equipment.tinh_trang%TYPE;
BEGIN
    IF NEW.ma_thiet_bi IS NULL THEN
        RETURN NEW; -- Để ràng buộc NOT NULL của cột loans.ma_thiet_bi phát lỗi 23502.
    END IF;

    SELECT e.tinh_trang
      INTO v_tinh_trang
      FROM equipment AS e
     WHERE e.ma_thiet_bi = NEW.ma_thiet_bi
       FOR SHARE;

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

-- Tac gia: Trung Hậu
CREATE OR REPLACE TRIGGER trg_kiem_tra_cap_thiet_bi
BEFORE INSERT ON loans
FOR EACH ROW
EXECUTE FUNCTION trg_kiem_tra_cap_thiet_bi_fn();

-- TODO (Toàn): trg_bao_ve_phieu_muon, BEFORE UPDATE trên loans.
-- Dùng OLD/NEW để chặn đổi thiết bị trên phiếu hoặc đảo trạng thái đã trả (R3).

-- TODO (Uy): trg_nhat_ky_xoa_phieu, AFTER DELETE trên loans.
-- Ghi bản chụp OLD khi xóa phiếu đã trả và phát lỗi nếu phiếu còn mượn (R4).

-- TODO (Uy): evt_ghi_nhat_ky_ddl tại ddl_command_end.
-- Đọc pg_event_trigger_ddl_commands() và ghi thời điểm, người chạy,
-- command tag, pha và định danh đối tượng khi có. Khi hàm không trả dòng
-- chi tiết cho lệnh đang ghi, lưu tối thiểu TG_TAG (R5).

-- TODO (Tú): evt_chan_drop_table tại sql_drop, lọc TAG 'DROP TABLE'.
-- Kiểm tra giờ CSDL nằm trong [bat_dau, ket_thuc). Ngoài khung thì phát lỗi
-- để hủy lệnh. Trong khung, lấy định danh đối tượng bằng
-- pg_event_trigger_dropped_objects() để ghi nhật ký (R6).

-- Bàn giao: 3 trigger bảng, 2 event trigger, các hàm xử lý tương ứng
-- và ít nhất một ca hợp lệ cùng một ca vi phạm cho từng trigger.
