#!/bin/bash
# Does maintenance_work_mem or buffering speed up an ip4r GiST build? Loads N rows once, then rebuilds the index per setting.
# usage: ./run_tuning.sh [rows=10000000] [pg major=18]      output: results/tuning-pg<V>-<rows>/
set -euo pipefail
N=${1:-10000000}; V=${2:-18}; C=gist-lab; OUT=results/tuning-pg$V-$N; mkdir -p "$OUT"
log() { echo "$(date -u +%FT%TZ) $*" | tee -a "$OUT/run.log"; }
q()   { docker exec -i "$C" psql -U postgres -X -v ON_ERROR_STOP=1 "$@"; }

log "start container postgres:$V-bookworm, rows=$N"
docker run --init -d --name "$C" --cpus 3 --memory 12g --shm-size 1g -e POSTGRES_PASSWORD=lab \
  "postgres:$V-bookworm" -c shared_buffers=3GB -c effective_cache_size=9GB -c maintenance_work_mem=256MB \
  -c work_mem=16MB -c max_parallel_maintenance_workers=2 -c max_wal_size=32GB -c checkpoint_timeout=30min \
  -c autovacuum=off >/dev/null
docker exec "$C" bash -c "apt-get update -qq && apt-get install -y -qq postgresql-$V-ip4r >/dev/null"
until docker exec "$C" pg_isready -U postgres -q; do sleep 1; done; sleep 2
for f in gen.sql table.sql; do docker cp "$f" "$C:/$f"; done
q -Atc "select version()" > "$OUT/env.txt"
docker exec "$C" bash -c 'dpkg-query -W "postgresql-*-ip4r"; echo cpus_visible=$(nproc)' >> "$OUT/env.txt"
q -v n="$N" -v out=/tmp/rows.csv -f /gen.sql
docker exec "$C" bash -c 'md5sum /tmp/rows.csv; stat -c "%s bytes" /tmp/rows.csv' > "$OUT/data.txt"
q -f /table.sql -c "COPY t (domain, ip_address, system_tag) FROM '/tmp/rows.csv' (FORMAT csv, HEADER true)" \
  -c "VACUUM (ANALYZE) t" -c "CHECKPOINT" >/dev/null

build() {  # label maintenance_work_mem buffering
  local f="$OUT/$1.out"
  q -c "DROP INDEX IF EXISTS t_ip_gist" -c "CHECKPOINT" -c "SET maintenance_work_mem = '$2'" -c "\\timing on" \
    -c "CREATE INDEX t_ip_gist ON t USING gist (iprange(ip_address)) WITH (buffering = $3)" \
    -c "SELECT current_setting('maintenance_work_mem') AS mwm, pg_relation_size('t_ip_gist') AS index_bytes" > "$f"
  log "$1 $(grep Time: "$f" | head -1)"
}
for r in 1 2; do
  build "mwm256MB-auto-$r" 256MB auto
  build "mwm1GB-auto-$r"   1GB   auto
  build "mwm4GB-auto-$r"   4GB   auto
done
build "mwm256MB-on-1" 256MB on
build "mwm4GB-on-1"   4GB   on
log "done"
