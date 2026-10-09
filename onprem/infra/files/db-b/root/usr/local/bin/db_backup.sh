#!/bin/bash
# 2차 Docker 이관 기술문서 DB편 8.9 원문 그대로 — 실제 db-a · db-b 에 없어(2026-10-08 확인) 3차 A-7 의 전제로 onprem 에 둔다. /root/.backup.cnf(백업 계정) · /backup 연결은 8.9 절차대로
# MariaDB · PostgreSQL 덤프 — 압축, 완료 표식 확인 뒤에만 보관본으로 두고, 성공한 쪽만 3일 넘은 것을 지운다
set -uo pipefail
umask 027
KEEP_MIN=4320
T=$(date +%Y%m%d_%H%M%S); rc=0
docker cp /root/.backup.cnf mariadb:/root/.backup.cnf
O=/backup/mariadb/all_db_$T.sql.gz
if docker exec mariadb mariadb-dump --defaults-extra-file=/root/.backup.cnf --all-databases \
     --single-transaction --routines --triggers --events | gzip > "$O.partial" \
   && gzip -t "$O.partial" && zcat "$O.partial" | tail -c 300 | grep -q 'Dump completed'; then
  mv "$O.partial" "$O"; find /backup/mariadb/ -name '*.sql.gz' -mmin +$KEEP_MIN -delete
else rm -f "$O.partial"; echo "MariaDB 덤프 실패" >&2; rc=1; fi
O=/backup/postgresql/all_db_$T.sql.gz
if docker exec -u postgres postgres pg_dumpall | gzip > "$O.partial" \
   && gzip -t "$O.partial" && zcat "$O.partial" | tail -c 300 | grep -q 'dump complete'; then
  mv "$O.partial" "$O"; find /backup/postgresql/ -name '*.sql.gz' -mmin +$KEEP_MIN -delete
else rm -f "$O.partial"; echo "PostgreSQL 덤프 실패" >&2; rc=1; fi
find /backup/ -name '*.partial' -mmin +180 -delete
exit $rc
