"""Diff a C2 trace against a port trace for one attack.

Usage: python3 compare.py <attack> [--verbose]
Reads out/<attack>.c2.json and out/<attack>.port.json, prints a report.
"""
import json, math, sys, collections

C2_CLASS = {'BoneV': 'bone', 'BoneH': 'bone', 'Platform1': 'platform', 'Platform2': 'platform',
            'GasterBlaster': 'blaster', 'BoneStabV': 'stab', 'BoneStabH': 'stab',
            'BoneStabWarn': 'stabwarn', 'GasterBlast1': 'beam', 'GasterBlast2': 'beam', 'GasterBlast3': 'beam'}
PORT_CLASS = {'bone': 'bone', 'platform': 'platform', 'gaster_blaster': 'blaster', 'bone_stab': 'stab'}
HAZARDS = ('bone', 'platform', 'blaster', 'stab')


def c2_box(o):
    name, uid, x, y, w, h, ang, op, vis, fr, hx, hy = o
    hx = 0.5 if hx is None else hx
    hy = 0.5 if hy is None else hy
    a = math.radians(ang)
    ca, sa = math.cos(a), math.sin(a)
    xs, ys = [], []
    for cx in (-hx * w, (1 - hx) * w):
        for cy in (-hy * h, (1 - hy) * h):
            xs.append(x + cx * ca - cy * sa)
            ys.append(y + cx * sa + cy * ca)
    return min(xs), min(ys), max(xs), max(ys)


def load_c2(attack):
    d = json.load(open(f'out/{attack}.c2.json'))
    tracks = collections.OrderedDict()  # uid -> {cls, frames: {t: box}}
    heart, hp, zone = {}, {}, {}
    for f in d['frames']:
        t = f['t']
        hp[t] = (f['hp'], f['kr'])
        for o in f['o']:
            name = o[0]
            if name == 'PlayerHeart':
                heart[t] = (o[2], o[3], o[8])
            elif name == 'CombatZone':
                zone[t] = tuple(round(v, 1) for v in c2_box(o))
            cls = C2_CLASS.get(name)
            if not cls or (not o[8] and cls not in ('bone', 'platform')):
                continue
            tr = tracks.setdefault((name, o[1]), {'cls': cls, 'name': name, 'f': {}, 'ang': o[6], 'op': {}})
            tr['f'][t] = c2_box(o)
            tr['op'][t] = o[7]
    sounds = [(t, n.replace('.ogg', '').lower()) for t, n, _ in d['sounds'] if t >= 0]
    return tracks, heart, hp, zone, sounds


def load_port(attack):
    d = json.load(open(f'out/{attack}.port.json'))
    tracks = collections.OrderedDict()
    heart, hp, zone = {}, {}, {}
    for f in d['frames']:
        t = f['t']
        hp[t] = (f['hp'], f['kr'])
        h = f['heart']
        heart[t] = (h.get('x'), h.get('y'), 1)
        if f['zone']:
            zone[t] = tuple(round(v, 1) for v in f['zone'])
        for e in f['e'] if isinstance(f['e'], list) else []:
            cls = PORT_CLASS.get(e['cls'])
            if not cls or e.get('x') is None or e.get('y') is None:
                continue
            if cls == 'bone':
                box = (e['x'] - e['width'] / 2, e['y'] - e['height'] / 2, e['x'] + e['width'] / 2, e['y'] + e['height'] / 2)
            elif cls == 'platform':
                box = tuple(e['hb']) if 'hb' in e else (e['x'], e['y'], e['x'] + e['width'], e['y'] + e['height'])
            elif cls == 'stab':
                if e.get('phase') == 'warn' or 'body' not in e:
                    wx, wy, ww, wh = e.get('warn', (0, 0, 0, 0))
                    tw = tracks.setdefault(('warn', e['id']), {'cls': 'stabwarn', 'name': 'warn', 'f': {}, 'op': {}})
                    tw['f'][t] = (wx, wy, wx + ww, wy + wh)
                    continue
                box = tuple(e['body'])
            else:
                box = (e['x'] - 1, e['y'] - 1, e['x'] + 1, e['y'] + 1)
                if 'beam' in e:
                    tb = tracks.setdefault(('beam', e['id']), {'cls': 'beam', 'name': 'beam', 'f': {}, 'op': {}})
                    x1, y1, x2, y2, w = e['beam']
                    tb['f'][t] = (min(x1, x2), min(y1, y2), max(x1, x2), max(y1, y2))
            tr = tracks.setdefault((cls, e['id']), {'cls': cls, 'name': e['cls'], 'f': {}, 'op': {}, 'raw': e})
            tr['f'][t] = box
    sounds = [(t, n.lower()) for t, n, _ in d['sounds'] if t >= 0]
    return tracks, heart, hp, zone, sounds


def center(b):
    return ((b[0] + b[2]) / 2, (b[1] + b[3]) / 2)


def size(b):
    return (b[2] - b[0], b[3] - b[1])


def first_hazard(tracks):
    ts = [min(tr['f']) for tr in tracks.values() if tr['cls'] in HAZARDS and tr['f']]
    return min(ts) if ts else None


def match(c2t, pt, off, cls):
    """Greedy match by spawn time then spawn position. Returns pairs and leftovers."""
    a = [tr for tr in c2t.values() if tr['cls'] == cls and tr['f']]
    b = [tr for tr in pt.values() if tr['cls'] == cls and tr['f']]
    a.sort(key=lambda tr: min(tr['f']))
    b.sort(key=lambda tr: min(tr['f']))
    cand = []
    for ia, ta in enumerate(a):
        sa = min(ta['f'])
        ca = center(ta['f'][sa])
        for ib, tb in enumerate(b):
            sb = min(tb['f']) - off
            if abs(sb - sa) > 30:
                continue
            cb = center(tb['f'][min(tb['f'])])
            cand.append((abs(sb - sa) * 4 + math.hypot(ca[0] - cb[0], ca[1] - cb[1]), ia, ib))
    cand.sort()
    pairs, used, useda = [], set(), set()
    for d, ia, ib in cand:
        if ia in useda or ib in used:
            continue
        useda.add(ia)
        used.add(ib)
        pairs.append((a[ia], b[ib]))
    left_a = [ta for ta in a if all(ta is p[0] for p in pairs) is False and not any(ta is p[0] for p in pairs)]
    left_b = [tb for i, tb in enumerate(b) if i not in used]
    return pairs, left_a, left_b, len(a), len(b)


def track_err(ta, tb, off):
    off = min(tb['f']) - min(ta['f'])
    errs = []
    for t, box in ta['f'].items():
        tb_box = tb['f'].get(t + off)
        if tb_box is None:
            continue
        (ax, ay), (bx, by) = center(box), center(tb_box)
        (aw, ah), (bw, bh) = size(box), size(tb_box)
        errs.append((t, math.hypot(ax - bx, ay - by), abs(aw - bw) + abs(ah - bh)))
    return errs


def fmt_box(b):
    return '(%.0f,%.0f %.0fx%.0f)' % (center(b) + size(b))


def report(attack, verbose=False):
    c2t, c2h, c2hp, c2z, c2s = load_c2(attack)
    pt, ph, php, pz, ps = load_port(attack)
    pmax = max(php) if php else 0
    for k in [k for k, tr in c2t.items() if min(tr['f']) > pmax]:
        del c2t[k]
    c2s = [(t, n) for t, n in c2s if t <= pmax]
    f1, f2 = first_hazard(c2t), first_hazard(pt)
    off = (f2 - f1) if f1 is not None and f2 is not None else 0
    print(f'=== {attack}: first hazard C2 t={f1} port t={f2} (offset {off} ticks)')
    out = {'attack': attack, 'offset': off, 'issues': []}
    for cls in ('bone', 'platform', 'blaster', 'beam', 'stab', 'stabwarn'):
        pairs, la, lb, na, nb = match(c2t, pt, off, cls)
        if na == 0 and nb == 0:
            continue
        line = f'  {cls}: C2 {na}, port {nb}, matched {len(pairs)}'
        dts, perr, serr, life = [], [], [], []
        for ta, tb in pairs:
            sa, sb = min(ta['f']), min(tb['f']) - off
            dts.append(sb - sa)
            e = track_err(ta, tb, off)
            if e:
                perr.append(max(x[1] for x in e))
                serr.append(max(x[2] for x in e))
            life.append((max(tb['f']) - min(tb['f'])) - (max(ta['f']) - min(ta['f'])))
        if pairs:
            line += f'; spawn dt min/med/max {min(dts)}/{sorted(dts)[len(dts)//2]}/{max(dts)}'
            if perr:
                line += f'; pos err med/max {sorted(perr)[len(perr)//2]:.1f}/{max(perr):.1f}px; size err max {max(serr):.1f}'
            line += f'; life diff med {sorted(life)[len(life)//2]} ticks'
        print(line)
        if verbose or len(la) or len(lb):
            for ta in la[:6]:
                s = min(ta['f'])
                print(f'    C2 only: {ta["name"]} t={s}..{max(ta["f"])} {fmt_box(ta["f"][s])}')
            for tb in lb[:6]:
                s = min(tb['f'])
                print(f'    port only: {tb["name"]} t={s - off}..{max(tb["f"]) - off} {fmt_box(tb["f"][s])}')
        bad = [(ta, tb) for ta, tb in pairs if (track_err(ta, tb, off) and max(x[1] for x in track_err(ta, tb, off)) > 6)]
        for ta, tb in [p for p in bad if all(t + (min(p[1]["f"]) - min(p[0]["f"])) in p[1]["f"] for t in p[0]["f"])][:4 if not verbose else 50]:
            e = track_err(ta, tb, off)
            worst = max(e, key=lambda x: x[1])
            t = worst[0]
            print(f'    drift {ta["name"]} spawn C2 t={min(ta["f"])} {fmt_box(ta["f"][min(ta["f"])])} port {fmt_box(tb["f"][min(tb["f"])])}; worst t={t}: C2 {fmt_box(ta["f"][t])} port {fmt_box(tb["f"][t + off])}')
    # Sounds (damage sounds depend on hits: counted separately)
    dmg = {'playerdamaged'}
    sa = [(t, n) for t, n in c2s if n not in dmg and 'megalovania' not in n]
    sb = [(t - off, n) for t, n in ps if n not in dmg and n != 'megalovania']
    ca, cb = collections.Counter(n for _, n in sa), collections.Counter(n for _, n in sb)
    print(f'  sounds C2 {dict(ca)} | port {dict(cb)}')
    used = set()
    sdts = collections.defaultdict(list)
    for t, n in sa:
        cands = [(abs(t2 - t), i) for i, (t2, n2) in enumerate(sb) if n2 == n and i not in used and abs(t2 - t) <= 30]
        if cands:
            d, i = min(cands)
            used.add(i)
            sdts[n].append(sb[i][0] - t)
        else:
            sdts[n + ' (C2 only)'].append(t)
    for i, (t, n) in enumerate(sb):
        if i not in used:
            sdts[n + ' (port only)'].append(t)
    for n, v in sdts.items():
        if 'only' in n:
            print(f'    {n}: t={v[:12]}{"..." if len(v) > 12 else ""}')
        elif any(abs(x) > 2 for x in v):
            print(f'    {n} dt: {v[:16]}')
    # Damage: hits while idle
    hits_a = sum(1 for t, n in c2s if n in dmg)
    hits_b = sum(1 for t, n in ps if n in dmg)
    print(f'  damage sounds (idle heart): C2 {hits_a}, port {hits_b}')
    # Zone
    za = [(t, z) for t, z in sorted(c2z.items())]
    zchanges_a = [(t, z) for i, (t, z) in enumerate(za) if i == 0 or z != za[i - 1][1]]
    zb = [(t - off, z) for t, z in sorted(pz.items())]
    zchanges_b = [(t, z) for i, (t, z) in enumerate(zb) if i == 0 or z != zb[i - 1][1]]
    def settle(ch):
        r = []
        for i, (t, z) in enumerate(ch):
            if i + 1 == len(ch) or ch[i + 1][0] - t > 3:
                r.append((t, z))
        return r
    print(f'  zone C2: {settle(zchanges_a)[:6]}')
    print(f'  zone port: {settle(zchanges_b)[:6]}')
    # Heart
    hm = [(t, c2h[t], ph.get(t + off)) for t in sorted(c2h) if ph.get(t + off) and c2h[t][0] is not None]
    if hm:
        worst = max(hm, key=lambda x: math.hypot(x[1][0] - x[2][0], x[1][1] - x[2][1]))
        ys = [(t, c2h[t][1], ph[t + off][1]) for t in sorted(c2h)[:40:4] if ph.get(t + off)]
        print(f'  heart y early (t, C2, port): {ys}')
        print(f'  heart: start C2 {hm[0][1][:2]} port {hm[0][2][:2]}; worst t={worst[0]} C2 {worst[1][:2]} port {worst[2][:2]}')


if __name__ == '__main__':
    report(sys.argv[1], '--verbose' in sys.argv)
