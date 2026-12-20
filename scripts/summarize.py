# Medians from the raw lab output only. usage: python3 summarize.py results/pg18-10000000
import re, sys, glob, os, statistics as st
d = sys.argv[1]
def t(f): return [float(x) for x in re.findall(r'Time: ([\d.]+) ms', open(f).read())]
print(open(f'{d}/env.txt').read().strip()); print(open(f'{d}/data.txt').read().strip())
med = {}
for shape in ['gist', 'range', 'btree', 'range_buffering']:
    runs = sorted(glob.glob(f'{d}/{shape}-[0-9].out'))
    b = [t(f)[3] / 1000 for f in runs]
    sizes = [re.search(r'^\s*(\d+) \|\s*(\d+) \|\s*(\d+)\s*$', open(f).read(), re.M).groups() for f in runs]
    med[shape] = st.median(b)
    print(f'{shape:16s} runs={len(b)} build_s median {st.median(b):7.1f} range {min(b):.1f}-{max(b):.1f}  rows={sizes[0][0]} index_MB={int(sizes[0][2])/2**20:.0f}')
print(f"ratios: gist/btree {med['gist']/med['btree']:.1f}x  gist/range {med['gist']/med['range']:.2f}x  range_buffering/range {med['range_buffering']/med['range']:.2f}x")
for shape in ['gist', 'range', 'btree']:
    s = open(f'{d}/query-{shape}.out').read(); ms = t(f'{d}/query-{shape}.out')[-15:]
    counts = re.findall(r'^\s+(\d+)$', s.split('== results')[1].split('== timings')[0], re.M)
    plans = re.findall(r'-> +((?:Parallel )?(?:Index Only Scan|Index Scan|Seq Scan|Bitmap Heap Scan) (?:using \S+ )?on t)\b', s)
    print(f'query {shape:6s} counts={counts} eq {st.median(ms[0:5]):.2f} ms  cidr {st.median(ms[5:10]):.2f} ms  ip= {st.median(ms[10:15]):.2f} ms  plans={plans}')
