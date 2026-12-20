CREATE EXTENSION IF NOT EXISTS ip4r;
-- one daily partition: domain, IP, tags, date
CREATE TABLE t (domain text, ip_address ip4r, system_tag jsonb, effective_date date DEFAULT '2026-04-26');
