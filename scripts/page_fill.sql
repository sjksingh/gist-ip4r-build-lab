-- Why does a GiST index built from IP-sorted rows end up bigger? Measure how full its leaf pages are.
-- Builds the same GiST index twice: on t (random row order) and on ts (same rows, sorted by IP).
-- usage: psql -f page_fill.sql   (after t is loaded)
\set ON_ERROR_STOP on
\pset pager off
CREATE EXTENSION IF NOT EXISTS pageinspect;
DROP TABLE IF EXISTS ts;
CREATE TABLE ts AS SELECT * FROM t ORDER BY ip_address;
VACUUM (ANALYZE) ts;
DROP INDEX IF EXISTS t_ip_gist;
\timing on
CREATE INDEX t_ip_gist  ON t  USING gist (iprange(ip_address));
CREATE INDEX ts_ip_gist ON ts USING gist (iprange(ip_address));
\timing off
-- leaf pages only; fill = used bytes / usable bytes per 8 kB page
WITH pages AS (
  SELECT idx, blk, h.lower, h.upper, h.special
  FROM (VALUES ('t_ip_gist'), ('ts_ip_gist')) v(idx),
       LATERAL generate_series(1, pg_relation_size(v.idx::regclass) / 8192 - 1) blk,
       LATERAL page_header(get_raw_page(v.idx, blk::int)) h,
       LATERAL gist_page_opaque_info(get_raw_page(v.idx, blk::int)) o
  WHERE 'leaf' = ANY (o.flags)
)
SELECT idx AS index,
       count(*) AS leaf_pages,
       round(avg(1 - (upper - lower)::numeric / (special - 24)) * 100, 1) AS avg_leaf_fill_pct,
       round(percentile_cont(0.5) WITHIN GROUP (ORDER BY 1 - (upper - lower)::numeric / (special - 24))::numeric * 100, 1) AS median_leaf_fill_pct,
       pg_size_pretty(pg_relation_size(idx::regclass)) AS index_size
FROM pages GROUP BY idx ORDER BY idx;
