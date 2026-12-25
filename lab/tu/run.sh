#!/bin/sh
# PostgreSQL 18, macOS/Linux. Chỉ dùng socket trong thư mục tạm riêng.
set -eu
cd "$(dirname "$0")"
bin=$(pg_config --bindir)
case "$("$bin/postgres" -V)" in
  *' 18.'*) ;;
  *) echo 'Cần PostgreSQL 18. Kiểm tra pg_config trong PATH.' >&2; exit 1 ;;
esac
umask 077
work=$(mktemp -d /tmp/dt24-tu.XXXXXXXX)
cleanup() {
  if [ -f "$work/data/postmaster.pid" ]; then
    "$bin/pg_ctl" -D "$work/data" -m fast -w stop >/dev/null || return 1
  fi
  rm -rf "$work"
}
trap cleanup EXIT
trap 'exit 1' INT TERM HUP
unset PGSERVICE PGHOSTADDR PGOPTIONS PGDATABASE
export PGHOST="$work" PGPORT=55432 PGUSER=tu_lab
"$bin/initdb" -D "$work/data" -U tu_lab --no-locale -E UTF8 --auth-local=trust --auth-host=reject >/dev/null
"$bin/pg_ctl" -D "$work/data" -l "$work/server.log" -o "-c listen_addresses='' -k $work -p $PGPORT" -w start >/dev/null || { cat "$work/server.log"; exit 1; }
"$bin/createdb" drop_table_lab
# Chỉ lấy khối của Tú, kể cả khi các thành viên khác đã bổ sung tệp 06.
sed -n '/^-- BEGIN TU R6$/,/^-- END TU R6$/p' ../../src/06_triggers.sql > "$work/r6.sql"
grep -q '^-- END TU R6$' "$work/r6.sql"
"$bin/psql" -X -v ON_ERROR_STOP=1 -P pager=off -d drop_table_lab \
  -f setup.sql -f "$work/r6.sql" -f tests.sql
