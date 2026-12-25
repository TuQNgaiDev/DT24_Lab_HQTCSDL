-- DT24 | Trigger nghiệp vụ và event trigger
-- Phụ trách tích hợp: Tú. Viết hàm xử lý trước CREATE TRIGGER tương ứng.
-- Đầu vào: Các bảng từ 01_schema.sql. Cài 3 trigger bảng trước 2 event trigger.
-- Mỗi tác giả đặt dòng "-- Tac gia: <họ tên>" ngay trên CREATE của mình.

-- Tac gia: Lê Trung Hậu
CREATE OR REPLACE FUNCTION trg_kiem_tra_cap_thiet_bi_fn()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_tinh_trang equipment.tinh_trang%TYPE;
BEGIN
    IF NEW.thoi_diem_tra > clock_timestamp() THEN
        RAISE EXCEPTION 'Thời điểm trả không được nằm trong tương lai'
            USING ERRCODE = '23514';
    END IF;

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

-- Tac gia: Lê Trung Hậu
CREATE OR REPLACE TRIGGER trg_kiem_tra_cap_thiet_bi
BEFORE INSERT ON loans
FOR EACH ROW
EXECUTE FUNCTION trg_kiem_tra_cap_thiet_bi_fn();

-- R3: chặn đổi thiết bị trên phiếu hoặc đảo trạng thái phiếu đã trả về đang mượn.
-- Tac gia: Nguyễn Đức Toàn
CREATE OR REPLACE FUNCTION trg_bao_ve_phieu_muon_fn()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.thoi_diem_tra > clock_timestamp() THEN
        RAISE EXCEPTION 'Thời điểm trả không được nằm trong tương lai'
            USING ERRCODE = '23514';
    END IF;

    IF NEW.ma_thiet_bi IS DISTINCT FROM OLD.ma_thiet_bi THEN
        RAISE EXCEPTION 'Không được phép đổi thiết bị trên phiếu % (từ % sang %)',
            OLD.ma_phieu, OLD.ma_thiet_bi, NEW.ma_thiet_bi
            USING ERRCODE = '23514';
    END IF;

    IF OLD.thoi_diem_tra IS NOT NULL AND NEW.thoi_diem_tra IS NULL THEN
        RAISE EXCEPTION 'Không được phép sửa phiếu % đã trả về trạng thái đang mượn',
            OLD.ma_phieu
            USING ERRCODE = '23514';
    END IF;

    RETURN NEW;
END;
$$;

-- Tac gia: Nguyễn Đức Toàn
CREATE OR REPLACE TRIGGER trg_bao_ve_phieu_muon
BEFORE UPDATE ON loans
FOR EACH ROW
EXECUTE FUNCTION trg_bao_ve_phieu_muon_fn();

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

-- BEGIN TU R6
-- R6: nhận thời điểm bắt đầu, loại thời điểm kết thúc. Lịch trống trả false.
-- Tac gia: Trần Văn Tú
CREATE FUNCTION public.r6_trong_gio_bao_tri(t timestamptz)
RETURNS boolean LANGUAGE sql STABLE AS $$
    SELECT EXISTS (
        SELECT 1 FROM public.maintenance_windows AS w
        WHERE w.bat_dau <= $1 AND $1 < w.ket_thuc
    );
$$;

-- Tac gia: Trần Văn Tú
CREATE FUNCTION public.fn_chan_drop_table()
RETURNS event_trigger LANGUAGE plpgsql AS $$
DECLARE
    thoi_diem timestamptz := clock_timestamp();
BEGIN
    IF NOT public.r6_trong_gio_bao_tri(thoi_diem) THEN
        RAISE EXCEPTION 'R6 - Ngoài giờ bảo trì, không được DROP TABLE'
            USING ERRCODE = 'P6001';
    END IF;

    -- Một lệnh có thể xóa nhiều bảng. Bỏ qua chỉ mục và đối tượng phụ thuộc.
    INSERT INTO public.ddl_audit_log
        (thoi_diem, command_tag, pha, doi_tuong, schema_name, object_type, command)
    SELECT thoi_diem, TG_TAG, TG_EVENT, d.object_identity,
           d.schema_name, d.object_type, current_query()
    FROM pg_catalog.pg_event_trigger_dropped_objects() AS d
    WHERE d.original AND d.object_type = 'table';
END;
$$;

-- Tac gia: Trần Văn Tú
CREATE EVENT TRIGGER evt_chan_drop_table
    ON sql_drop WHEN TAG IN ('DROP TABLE')
    EXECUTE FUNCTION public.fn_chan_drop_table();
-- END TU R6

-- Bàn giao: 3 trigger bảng, 2 event trigger, các hàm xử lý tương ứng
-- và ít nhất một ca hợp lệ cùng một ca vi phạm cho từng trigger.
