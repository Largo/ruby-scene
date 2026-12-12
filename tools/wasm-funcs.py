# Function body sizes of a wasm built with --profiling-funcs: python3 -I wasm-funcs.py file.wasm [top]
import sys
d = open(sys.argv[1], 'rb').read()
def leb(p):
    r = s = 0
    while True:
        b = d[p]; p += 1; r |= (b & 0x7f) << s; s += 7
        if b < 0x80: return r, p
p = 8; imports = 0; bodies = []; names = {}
while p < len(d):
    sid = d[p]; p += 1; size, p = leb(p); end = p + size
    if sid == 2:
        n, q = leb(p)
        for _ in range(n):
            l, q = leb(q); q += l; l, q = leb(q); q += l
            kind = d[q]; q += 1
            if kind == 0: _, q = leb(q); imports += 1
            elif kind == 1: q += 1; f, q = leb(q); _, q = leb(q); q = q + (leb(q)[1]-q if f & 1 else 0)
            elif kind == 2: f, q = leb(q); _, q = leb(q); q = leb(q)[1] if f & 1 else q
            elif kind == 3: q += 2
            elif kind == 4: q += 1; _, q = leb(q)
    elif sid == 10:
        n, q = leb(p)
        for _ in range(n):
            l, q = leb(q); bodies.append(l); q += l
    elif sid == 0:
        l, q = leb(p); nm = d[q:q+l]; q += l
        if nm == b'name':
            while q < end:
                sub = d[q]; q += 1; sl, q = leb(q); se = q + sl
                if sub == 1:
                    n, r = leb(q)
                    for _ in range(n):
                        i, r = leb(r); l, r = leb(r); names[i] = d[r:r+l].decode('utf8', 'replace'); r += l
                q = se
    p = end
items = sorted(((s, names.get(i + imports, '?')) for i, s in enumerate(bodies)), reverse=True)
total = sum(bodies)
print('code bytes', total, 'functions', len(bodies))
groups = {}
for s, n in items:
    k = 'regexp' if n.startswith('re_') or 'Regexp' in n or '_re_' in n else n.split('_')[0] + '_' + (n.split('_')[1] if '_' in n else '')
    groups[k] = groups.get(k, 0) + s
for s, n in items[:int(sys.argv[2]) if len(sys.argv) > 2 else 40]: print(s, n)
