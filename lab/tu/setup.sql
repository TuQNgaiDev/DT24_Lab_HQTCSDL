-- Chỉ dùng trong cụm tạm do run.sh tạo.
SET TIME ZONE 'Asia/Ho_Chi_Minh';
SELECT current_database(), current_setting('server_version'), current_user;
DO $$
BEGIN
    IF current_database() <> 'drop_table_lab' OR current_user <> 'tu_lab' THEN
        RAISE EXCEPTION 'Sai môi trường thử R6';
    END IF;
END $$;
-- Dùng đúng lược đồ của Hậu để thử cả nhật ký sql_drop.
\ir ../../src/01_schema.sql
CREATE TABLE public.drop_test_table (id integer PRIMARY KEY, ten text NOT NULL);
INSERT INTO public.drop_test_table VALUES (1, 'Hệ quản trị CSDL'), (2, 'Mạng máy tính');
TABLE public.drop_test_table;
