-- Deterministic mock rows: one /32 IPv4 per row, all unique, random order, ~66 B per CSV row.
-- ip = (i * 2654435761) mod 2^32 : odd multiplier => bijection on [0,2^32) => unique, scrambled order. No random(): byte-identical on any PG.
-- usage: psql -v n=50000000 -v out=/var/lib/postgresql/data/gen/rows.csv -f gen.sql
\set ON_ERROR_STOP on
COPY (
  SELECT 'host' || (i % 4000000) || '.ex' || (i % 97) || '.com'                         AS domain,
         ((x >> 24) & 255) || '.' || ((x >> 16) & 255) || '.' || ((x >> 8) & 255) || '.' || (x & 255) AS ip_address,
         '[{"system_tag": "' || (ARRAY['cdn','cloud','hosting','vpn','mail'])[1 + (i % 5)::int] || '"}]' AS system_tag
  FROM (SELECT i, (i * 2654435761) % 4294967296 AS x FROM generate_series(1::bigint, :n::bigint) AS i) s
) TO :'out' WITH (FORMAT csv, HEADER true);
