#!/bin/bash
# GiST vs B-tree on ip4r: one throwaway Postgres container, N mock rows, 3 rounds of builds + query bench.
# usage: ./run_all.sh [rows=10000000] [pg major=18]      output: results/pg<V>-<rows>/
set -euo pipefail
N=${1:-10000000}; V=${2:-18}; C=gist-lab; OUT=results/pg$V-$N; mkdir -p "$OUT"
log() { echo "$(date -u +%FT%TZ) $*" | tee -a "$OUT/run.log"; }
q()   { docker exec -i "$C" psql -U postgres -X -v ON_ERROR_STOP=1 "$@"; }

GIST='CREATE INDEX t_ip_gist ON t USING gist (iprange(ip_address));'
RANGE="CREATE INDEX t_ip_rng ON t USING gist (int8range(lower(ip_address)::bigint, upper(ip_address)::bigint, '[]'));"
BTREE='CREATE INDEX t_ip_bt ON t USING btree (ip_address);'
RANGE_BUF="CREATE INDEX t_ip_rng_buf ON t USING gist (int8range(lower(ip_address)::bigint, upper(ip_address)::bigint, '[]')) WITH (buffering = on);"

log "start container postgres:$V-bookworm, rows=$N"
docker run --init -d --name "$C" --cpus 3 --memory 12g --shm-size 1g -e POSTGRES_PASSWORD=lab \
  "postgres:$V-bookworm" -c shared_buffers=3GB -c effective_cache_size=9GB -c maintenance_work_mem=256MB \
  -c work_mem=16MB -c max_parallel_maintenance_workers=2 -c max_wal_size=32GB -c checkpoint_timeout=30min \
  -c autovacuum=off >/dev/null
docker exec "$C" bash -c "apt-get update -qq && apt-get install -y -qq postgresql-$V-ip4r >/dev/null"
until docker exec "$C" pg_isready -U postgres -q; do sleep 1; done; sleep 2
for f in gen.sql table.sql query_bench.sql; do docker cp "$f" "$C:/$f"; done
q -Atc "select version()" > "$OUT/env.txt"
docker exec "$C" bash -c 'dpkg-query -W "postgresql-*-ip4r"; echo cpus_visible=$(nproc)' >> "$OUT/env.txt"

log "generate $N rows"
q -v n="$N" -v out=/tmp/rows.csv -f /gen.sql
docker exec "$C" bash -c 'md5sum /tmp/rows.csv; stat -c "%s bytes" /tmp/rows.csv' > "$OUT/data.txt"

build() {  # label run index_sql
  local f="$OUT/$1-$2.out"
  q -c "DROP TABLE IF EXISTS t" -f /table.sql >/dev/null
  q -c "\\timing on" -c "COPY t (domain, ip_address, system_tag) FROM '/tmp/rows.csv' (FORMAT csv, HEADER true)" \
    -c "VACUUM (ANALYZE) t" -c "CHECKPOINT" -c "$3" -c "CHECKPOINT" \
    -c "SELECT count(*) AS rows, pg_relation_size('t') AS table_bytes, pg_indexes_size('t') AS index_bytes FROM t" > "$f"
  log "$1-$2 $(grep Time: "$f" | sed -n 4p)"
}

for r in 1 2 3; do
  build gist  "$r" "$GIST";  [ "$r" = 3 ] && q -v shape=gist  -v n="$N" -f /query_bench.sql > "$OUT/query-gist.out"
  build range "$r" "$RANGE"; [ "$r" = 3 ] && q -v shape=range -v n="$N" -f /query_bench.sql > "$OUT/query-range.out"
  build btree "$r" "$BTREE"; [ "$r" = 3 ] && q -v shape=btree -v n="$N" -f /query_bench.sql > "$OUT/query-btree.out"
done
build range_buffering 1 "$RANGE_BUF"
log "done"
