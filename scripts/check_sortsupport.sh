#!/bin/bash
# Runs the post's sortsupport catalog query, verbatim except the index name, against three index types.
set -euo pipefail
C=gist-lab; V=${1:-18}
docker run --init -d --name "$C" -e POSTGRES_PASSWORD=lab "postgres:$V-bookworm" >/dev/null
docker exec "$C" bash -c "apt-get update -qq && apt-get install -y -qq postgresql-$V-ip4r >/dev/null"
until docker exec "$C" pg_isready -U postgres -q; do sleep 1; done; sleep 2
docker exec -i "$C" psql -U postgres -X -q -v ON_ERROR_STOP=1 <<'SQL'
CREATE EXTENSION ip4r;
CREATE TABLE t (ip_address ip4r);
CREATE INDEX t_ip_gist ON t USING gist (iprange(ip_address));
CREATE INDEX t_ip_rng  ON t USING gist (int8range(lower(ip_address)::bigint, upper(ip_address)::bigint, '[]'));
CREATE INDEX t_ip_bt   ON t USING btree (ip_address);
SQL
docker exec "$C" psql -U postgres -Atc "select version()"
for idx in t_ip_gist t_ip_rng t_ip_bt; do
  echo "== $idx"
  sed "s/'your_index'/'$idx'/" check_sortsupport.sql | docker exec -i "$C" psql -U postgres -X -v ON_ERROR_STOP=1
done
