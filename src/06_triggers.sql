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

-- R4: lỗi từ AFTER DELETE hủy cả câu DELETE, kể cả khi xóa nhiều dòng.
-- Tac gia: Nguyễn Triệu Phúc Uy
CREATE OR REPLACE FUNCTION trg_nhat_ky_xoa_phieu_fn()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.thoi_diem_tra IS NULL THEN
        RAISE EXCEPTION 'Không thể xóa phiếu % còn đang mượn', OLD.ma_phieu
            USING ERRCODE = '23514';
    END IF;

    INSERT INTO public.loan_deletion_log (ma_phieu, anh_chup)
    VALUES (OLD.ma_phieu, to_jsonb(OLD));
    RETURN OLD;
END;
$$;

-- Tac gia: Nguyễn Triệu Phúc Uy
CREATE TRIGGER trg_nhat_ky_xoa_phieu
AFTER DELETE ON loans
FOR EACH ROW
EXECUTE FUNCTION trg_nhat_ky_xoa_phieu_fn();

-- R5: người thực hiện, thời điểm và mã giao dịch lấy theo DEFAULT của 01.
-- Tac gia: Nguyễn Triệu Phúc Uy
CREATE OR REPLACE FUNCTION evt_ghi_nhat_ky_ddl_fn()
RETURNS event_trigger
LANGUAGE plpgsql
AS $$
BEGIN
    INSERT INTO public.ddl_audit_log
        (command_tag, pha, doi_tuong, schema_name, object_type, command)
    SELECT d.command_tag, TG_EVENT, d.object_identity, d.schema_name, d.object_type, current_query()
    FROM pg_event_trigger_ddl_commands() AS d;

    -- DROP TABLE có thể không trả dòng chi tiết. Định danh khi xóa do sql_drop ghi.
    IF NOT FOUND THEN
        INSERT INTO public.ddl_audit_log (command_tag, pha, command)
        VALUES (TG_TAG, TG_EVENT, current_query());
    END IF;
END;
$$;

-- Tac gia: Nguyễn Triệu Phúc Uy
CREATE EVENT TRIGGER evt_ghi_nhat_ky_ddl
ON ddl_command_end
EXECUTE FUNCTION evt_ghi_nhat_ky_ddl_fn();

-- TODO (Tú): evt_chan_drop_table tại sql_drop, lọc TAG 'DROP TABLE'.
-- Kiểm tra giờ CSDL nằm trong [bat_dau, ket_thuc). Ngoài khung thì phát lỗi
-- để hủy lệnh. Trong khung, lấy định danh đối tượng bằng
-- pg_event_trigger_dropped_objects() để ghi nhật ký (R6).

-- Bàn giao: 3 trigger bảng, 2 event trigger, các hàm xử lý tương ứng
-- và ít nhất một ca hợp lệ cùng một ca vi phạm cho từng trigger.
