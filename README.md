# gist-ip4r-build-lab

Companion lab for the Medium post **[Our Nightly GiST Index Step Took 3.5 Hours. Here's What Each Fix Actually Buys](https://medium.com/@sjksingh/our-nightly-gist-index-step-took-3-5-hours-heres-what-each-fix-actually-buys-3b4195be3b6a)**.

![Short answer](images/tbl-1.png)

It measures every lever for a slow GiST build on single-IP rows (`ip4r`): `maintenance_work_mem`, `buffering`, pre-sorted input, `int8range` (PostgreSQL 18 sorted build), and a plain B-tree, plus the query latency of each index.

## Run it
Needs Docker and about 5 GB of free disk at 10M rows. Each script starts one throwaway container named `gist-lab` (`--init`, 3 CPUs, 12 GB) and leaves it running for inspection: `docker rm -f gist-lab` when done.

```
cd scripts
./run_all.sh 10000000 18      # ~20 min: ip4r GiST vs int8range GiST vs B-tree, 3 rounds + query bench
docker rm -f gist-lab
./run_tuning.sh 10000000 18   # ~25 min: maintenance_work_mem 256MB/1GB/4GB, buffering=on
docker cp page_fill.sql gist-lab:/page_fill.sql && docker exec gist-lab psql -U postgres -X -f /page_fill.sql   # leaf fill, random vs sorted
docker rm -f gist-lab
python3 summarize.py results/pg18-10000000
./check_sortsupport.sh 18 && docker rm -f gist-lab   # the post's catalog query on three index types
```

Your runs write to `scripts/results/`; ours are in `results/` at the top of the repo (`python3 scripts/summarize.py results/pg18-10000000`).

## Expected results (PostgreSQL 18.7, ip4r 2.4.3, 10M rows)
| Index | Build (median of 3) | Size |
|---|---|---|
| GiST `iprange(ip_address)` | 148.6 s | 514 MB |
| GiST `int8range(...)` | 43.7 s | 347 MB |
| B-tree `ip_address` | 7.0 s | 214 MB |
| GiST `int8range` with `buffering = on` | 183.3 s (1 run) | 516 MB |

Raw output of every run is in `results/`, including the tuning runs (`maintenance_work_mem`, `buffering`), the leaf-page fill check and the catalog check. Your seconds will differ; the ratios are the point.

## Files
- `scripts/gen.sql` deterministic data generator (unique IPv4 per row, scrambled order)
- `scripts/table.sql`, `scripts/query_bench.sql`, `scripts/run_all.sh`, `scripts/run_tuning.sh`, `scripts/page_fill.sql`, `scripts/check_sortsupport.{sh,sql}`, `scripts/summarize.py`
- `results/` raw psql output, `images/` the post's tables

Tested December 2026. Views are my own.
