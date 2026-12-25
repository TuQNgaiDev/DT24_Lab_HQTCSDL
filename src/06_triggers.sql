-- R1. Khóa dòng lớp trước khi đếm để tuần tự hóa việc nhận chỗ ở READ COMMITTED.
-- Tac gia: Lê Trung Hậu
CREATE FUNCTION kiem_tra_lop(p_lop text, p_hp text) RETURNS void
LANGUAGE plpgsql AS $$
DECLARE
    v_lop course_classes%ROWTYPE;
BEGIN
    IF p_lop IS NULL OR p_hp IS NULL THEN
        RAISE EXCEPTION 'Mã lớp và mã học phần không được để trống (NULL)' USING ERRCODE='23502';
    END IF;
    SELECT * INTO v_lop FROM course_classes WHERE ma_lop=p_lop FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không có lớp %',p_lop USING ERRCODE='23503';
    END IF;
    IF v_lop.ma_hp IS DISTINCT FROM p_hp THEN
        RAISE EXCEPTION 'Lớp % không thuộc học phần %',p_lop,p_hp USING ERRCODE='23514';
    END IF;
    IF NOT v_lop.mo_dang_ky THEN
        RAISE EXCEPTION 'Lớp % đã đóng đăng ký',p_lop USING ERRCODE='23514';
    END IF;
    IF (SELECT count(*) FROM registrations WHERE ma_lop=p_lop AND huy_luc IS NULL)
        >= v_lop.si_so_toi_da THEN
        RAISE EXCEPTION 'Lớp % đã đủ sĩ số',p_lop USING ERRCODE='23514';
    END IF;
END $$;

-- Tac gia: Lê Trung Hậu
CREATE FUNCTION fn_kiem_tra_dang_ky() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_hoat_dong boolean;
BEGIN
    IF NEW.ma_sv IS NULL OR NEW.ma_lop IS NULL OR NEW.ma_hp IS NULL THEN
        RETURN NEW; -- Để ràng buộc NOT NULL của bảng registrations phát lỗi 23502.
    END IF;
    IF NEW.huy_luc IS NOT NULL THEN
        RAISE EXCEPTION 'Không được thêm đăng ký ở trạng thái đã hủy' USING ERRCODE='23514';
    END IF;
    SELECT hoat_dong INTO v_hoat_dong FROM students WHERE ma_sv=NEW.ma_sv FOR SHARE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Không tìm thấy sinh viên %',NEW.ma_sv USING ERRCODE='23503';
    END IF;
    IF NOT v_hoat_dong THEN
        RAISE EXCEPTION 'Sinh viên % không còn hoạt động',NEW.ma_sv USING ERRCODE='23514';
    END IF;
    PERFORM kiem_tra_lop(NEW.ma_lop,NEW.ma_hp);
    RETURN NEW;
END $$;
-- Tac gia: Lê Trung Hậu
CREATE TRIGGER trg_kiem_tra_dang_ky BEFORE INSERT ON registrations
FOR EACH ROW EXECUTE FUNCTION fn_kiem_tra_dang_ky();

-- R1. Không cho hạ sức chứa lớp xuống dưới số sinh viên đang đăng ký hiệu lực.
-- Khóa dòng UPDATE trên course_classes tự tuần tự hóa với FOR UPDATE trong kiem_tra_lop.
-- Tac gia: Lê Trung Hậu
CREATE FUNCTION fn_kiem_tra_si_so_lop() RETURNS trigger LANGUAGE plpgsql AS $$
DECLARE
    v_da_dk bigint;
BEGIN
    IF NEW.si_so_toi_da IS NULL OR NEW.si_so_toi_da <= 0 THEN
        RETURN NEW; -- Để ràng buộc NOT NULL (23502) và CHECK (23514) của bảng xử lý.
    END IF;
    SELECT count(*) INTO v_da_dk
    FROM registrations
    WHERE ma_lop = OLD.ma_lop AND huy_luc IS NULL;
    IF NEW.si_so_toi_da < v_da_dk THEN
        RAISE EXCEPTION 'Không thể hạ sĩ số tối đa lớp % xuống % khi đang có % sinh viên đăng ký',
            OLD.ma_lop, NEW.si_so_toi_da, v_da_dk USING ERRCODE='23514';
    END IF;
    RETURN NEW;
END $$;
-- Tac gia: Lê Trung Hậu
CREATE TRIGGER trg_kiem_tra_si_so_lop BEFORE UPDATE OF si_so_toi_da ON course_classes
FOR EACH ROW EXECUTE FUNCTION fn_kiem_tra_si_so_lop();

-- R3. Bảo vệ lịch sử và kiểm tra lại chỗ trống ở lớp đích.
-- Tac gia: Nguyễn Đức Toàn
CREATE FUNCTION fn_bao_ve_dang_ky() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.huy_luc IS NOT NULL OR
       (NEW.ma_sv,NEW.ma_hp,NEW.dang_ky_luc) IS DISTINCT FROM (OLD.ma_sv,OLD.ma_hp,OLD.dang_ky_luc) THEN
        RAISE EXCEPTION 'Không được sửa đăng ký đã hủy hoặc đổi sinh viên, học phần, thời điểm'
            USING ERRCODE='23514';
    END IF;
    IF NEW.huy_luc > clock_timestamp() THEN
        RAISE EXCEPTION 'Không được hủy trong tương lai' USING ERRCODE='23514';
    END IF;
    IF NEW.ma_lop IS DISTINCT FROM OLD.ma_lop THEN
        IF NEW.huy_luc IS NOT NULL THEN
            RAISE EXCEPTION 'Không chuyển lớp đồng thời với hủy' USING ERRCODE='23514';
        END IF;
        PERFORM kiem_tra_lop(NEW.ma_lop,OLD.ma_hp);
    END IF;
    RETURN NEW;
END $$;
-- Tac gia: Nguyễn Đức Toàn
CREATE TRIGGER trg_bao_ve_dang_ky BEFORE UPDATE ON registrations
FOR EACH ROW EXECUTE FUNCTION fn_bao_ve_dang_ky();

-- R4. Hủy là UPDATE. Chỉ DELETE mới lưu OLD; lỗi ở AFTER hủy cả câu DELETE.
-- Tac gia: Nguyễn Triệu Phúc Uy
CREATE FUNCTION fn_nhat_ky_xoa_dang_ky() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
    IF OLD.huy_luc IS NULL THEN
        RAISE EXCEPTION 'Đăng ký % còn hiệu lực', OLD.ma_dk USING ERRCODE = '23514';
    END IF;
    -- Dùng đúng bảng nhật ký của 01, kể cả khi phiên có bảng tạm cùng tên.
    INSERT INTO public.registration_deletion_log (ma_dk, anh_chup)
    VALUES (OLD.ma_dk, to_jsonb(OLD));
    RETURN OLD;
END $$;
-- Tac gia: Nguyễn Triệu Phúc Uy
CREATE TRIGGER trg_nhat_ky_xoa_dang_ky AFTER DELETE ON registrations
FOR EACH ROW EXECUTE FUNCTION fn_nhat_ky_xoa_dang_ky();

-- R5: dùng quyền của chủ hàm để ghi log, không cấp INSERT cho người chạy DDL.
-- Trong hàm này current_user là chủ hàm, session_user là tài khoản của phiên.
-- Tac gia: Nguyễn Triệu Phúc Uy
CREATE OR REPLACE FUNCTION evt_ghi_nhat_ky_ddl_fn()
RETURNS event_trigger
LANGUAGE plpgsql
SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
    INSERT INTO public.ddl_audit_log
        (nguoi_thuc_hien, command_tag, pha, doi_tuong, schema_name, object_type, command)
    SELECT session_user, d.command_tag, TG_EVENT, d.object_identity, d.schema_name, d.object_type, current_query()
    FROM pg_catalog.pg_event_trigger_ddl_commands() AS d;

    -- DROP TABLE có thể không trả dòng chi tiết. Định danh khi xóa do sql_drop ghi.
    IF NOT FOUND THEN
        INSERT INTO public.ddl_audit_log (nguoi_thuc_hien, command_tag, pha, command)
        VALUES (session_user, TG_TAG, TG_EVENT, current_query());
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

-- SECURITY DEFINER để tài khoản thường không cần quyền trên hai bảng quản trị.
-- Vì vậy phải ghi session_user: current_user trong hàm là chủ sở hữu hàm.
-- Tac gia: Trần Văn Tú
CREATE FUNCTION public.fn_chan_drop_table()
RETURNS event_trigger LANGUAGE plpgsql
SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE
    thoi_diem timestamptz := clock_timestamp();
BEGIN
    -- Schema rỗng hoặc bảng tạm không làm mất dữ liệu cần bảo vệ.
    IF NOT EXISTS (SELECT FROM pg_event_trigger_dropped_objects() AS d
                   WHERE d.object_type = 'table' AND NOT d.is_temporary) THEN
        RETURN;
    END IF;

    IF NOT public.r6_trong_gio_bao_tri(thoi_diem) THEN
        RAISE EXCEPTION 'R6 - Ngoài giờ bảo trì, không được xóa bảng bằng %', TG_TAG
            USING ERRCODE = 'P6001';
    END IF;

    -- Ghi mọi bảng bị xóa, kể cả bảng con và bảng mất theo schema.
    INSERT INTO public.ddl_audit_log
        (thoi_diem, nguoi_thuc_hien, command_tag, pha, doi_tuong, schema_name, object_type, command)
    SELECT thoi_diem, session_user, TG_TAG, TG_EVENT, d.object_identity,
           d.schema_name, d.object_type, current_query()
    FROM pg_event_trigger_dropped_objects() AS d
    WHERE d.object_type = 'table' AND NOT d.is_temporary;
END;
$$;

-- DROP SCHEMA ... CASCADE và DROP OWNED cũng có thể xóa bảng.
-- Tac gia: Trần Văn Tú
CREATE EVENT TRIGGER evt_chan_drop_table
    ON sql_drop WHEN TAG IN ('DROP TABLE', 'DROP SCHEMA', 'DROP OWNED')
    EXECUTE FUNCTION public.fn_chan_drop_table();
-- END TU R6
