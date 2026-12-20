-- Query latency per index shape: the two join shapes an API ran against this table, plus a plain IP lookup.
-- Probes are deterministic: 1,000 IPs that exist in t (every n/1000-th generator row) and the /24 CIDRs that hold them.
-- usage: psql -v shape=gist|btree|range -v n=<rows in t> -f query_bench.sql   (run after that shape's index exists on t)
\set ON_ERROR_STOP on
\pset pager off
\timing off
DROP TABLE IF EXISTS probe_ip; CREATE TABLE probe_ip AS
  SELECT ((x >> 24) & 255) || '.' || ((x >> 16) & 255) || '.' || ((x >> 8) & 255) || '.' || (x & 255) AS ip_txt,
         ((x >> 24) & 255) || '.' || ((x >> 16) & 255) || '.' || ((x >> 8) & 255) || '.0/24' AS cidr_txt
  FROM (SELECT (i * 2654435761) % 4294967296 AS x FROM generate_series((:n/1000)::bigint, :n::bigint, (:n/1000)::bigint) i) s;
DROP TABLE IF EXISTS p; CREATE TABLE p AS SELECT ip_txt::ip4r AS ip, cidr_txt::ip4r AS cidr FROM probe_ip;
ANALYZE p; ANALYZE t;
\echo == shape :shape
SELECT :'shape' = 'gist' AS is_gist, :'shape' = 'btree' AS is_btree, :'shape' = 'range' AS is_range \gset
\if :is_gist
  \set q1 'SELECT count(*) FROM p JOIN t ON iprange(p.ip) = iprange(t.ip_address)'
  \set q2 'SELECT count(*) FROM p JOIN t ON iprange(p.cidr) && iprange(t.ip_address)'
\elif :is_btree
  \set q1 'SELECT count(*) FROM p JOIN t ON t.ip_address = p.ip'
  \set q2 'SELECT count(*) FROM p JOIN t ON t.ip_address >= ip4r(lower(p.cidr)) AND t.ip_address <= ip4r(upper(p.cidr))'
\else
  \set q1 'SELECT count(*) FROM p JOIN t ON int8range(lower(p.ip)::bigint, upper(p.ip)::bigint, ''[]'') = int8range(lower(t.ip_address)::bigint, upper(t.ip_address)::bigint, ''[]'')'
  \set q2 'SELECT count(*) FROM p JOIN t ON int8range(lower(p.cidr)::bigint, upper(p.cidr)::bigint, ''[]'') && int8range(lower(t.ip_address)::bigint, upper(t.ip_address)::bigint, ''[]'')'
\endif
-- g: the generator row in the middle of the table, looked up by plain column equality
SELECT ((x >> 24) & 255) || '.' || ((x >> 16) & 255) || '.' || ((x >> 8) & 255) || '.' || (x & 255) AS gip
  FROM (SELECT ((:n/2)::bigint * 2654435761) % 4294967296 AS x) s \gset
\set g 'SELECT count(*) FROM t WHERE ip_address = ' :'gip'
\echo == plans
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING OFF) :q1;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING OFF) :q2;
EXPLAIN (ANALYZE, BUFFERS, COSTS OFF, TIMING OFF) :g;
\echo == results (row counts must match across shapes)
:q1; :q2; :g;
\echo == timings: 1 warm-up + 5 timed each
\o /dev/null
:q1; :q2; :g;
\o
\timing on
:q1; :q1; :q1; :q1; :q1;
:q2; :q2; :q2; :q2; :q2;
:g; :g; :g; :g; :g;
