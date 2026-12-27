#!/usr/bin/env python3
"""What it does: makes superglue's two small tables for the synth macros, mother/data/tags.tsv and mother/data/sounds.tsv.
How to run it: python3 mother/tools/sounds.py <Tally.json> <patch-tags.tsv>
What to learn from it: the tally lists 12,000 values, but all of them follow from two tags and a few rules. So superglue
gets the rules, and of each sound only what they can't tell: its tags, its layers, and how far each EQ band goes."""
import json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__)); ROOT = os.path.join(HERE, '..', '..')
FILES = {0x31: '/seqtrak/track/{p}/sound/', 0x41: '/seqtrak/track/{p}/element/{e}/', 0x42: '/seqtrak/track/{p}/element/{e}/'}

def paths():
    """superglue's name of every address: (high, is LFO, low) -> path below the track"""
    out = {}
    for line in open(os.path.join(ROOT, 'seqtrak/data/parameters.tsv'), encoding='utf-8'):
        c = line.rstrip('\n').split('\t')
        if c[0].startswith('#') or not int(c[1]) in FILES or not c[0].startswith(FILES[int(c[1])]): continue
        if int(c[1]) == 0x31 and int(c[2]) not in (0x10, 0x40): continue
        out.setdefault((int(c[1]), int(c[2]) == 0x40, int(c[4])), c[0].replace('/seqtrak/track/{p}/', ''))
    return out

def tags(source):
    P = paths(); out = ['# Made by mother/tools/sounds.py. The rules that turn two tags into eight macros.',
        '# target: code, setting', '# macro: code, name, moves as setting@layer:bottom:top:start',
        '# slots: category, strips 1-4, strips 5-7 without a type, spare', '# type: category, word, strips 5-7, spare, own strip 4',
        '# axis: group, strip 8', '# character: group, word, how far: strips 1 to 4, 5-7, 8']
    for line in open(source, encoding='utf-8'):
        if line.startswith('#') or not line.strip(): continue
        k, *c = line.rstrip('\n').split('\t')
        if k == 'target':
            if c[1].startswith('CC'): row = [c[0], '']
            else: h, m, l = c[1].split(); row = [c[0], P[int(h, 16), h == '31' and m[0] == '4', int(l, 16)]]
        elif k == 'macro': row = c[:3]
        elif k == 'slots': row = [c[0], c[2], c[3], c[4]]
        elif k == 'type': row = [c[0], c[1], c[2], c[3], c[7] if len(c) > 7 else '']
        elif k == 'axis': row = c[:2]
        elif k == 'character': row = c[:8]
        else: continue
        out.append('\t'.join([k, *row]))
    return out

def sounds(source):
    out = ['# Made by mother/tools/sounds.py. A line can be added by hand: only name, category and one tag are needed.',
        '# name, category, tag 1, tag 2, layers in their order, safe: strip:percent above which it gets much louder,',
        '# Boost: steps for low, mid and high gain and the volume']
    for p in sorted(json.load(open(source, encoding='utf-8'))['patches'], key=lambda p: p['name']):
        b = p['eq_boost']; tags = p['tags'] + [''] * (2 - len(p['tags']))
        safe = ';'.join(f"{s['strip']}:{s['safe_to']}" for s in p['strips'] if s['safe_to'] < 100)
        boost = ';'.join(str(x) for x in [b['raw_to'][k] - b['raw_from'][k] for k in ('low', 'mid', 'high')] + [b['volume_to'] - b['volume_from']])
        out.append('\t'.join([p['name'], p['category'], *tags, ';'.join(p['layers']), safe, boost]))
    return out

if __name__ == '__main__':
    if len(sys.argv) != 3: sys.exit(__doc__)
    for name, rows in (('sounds.tsv', sounds(sys.argv[1])), ('tags.tsv', tags(sys.argv[2]))):
        with open(os.path.join(ROOT, 'mother/data', name), 'w', encoding='utf-8') as f: f.write('\n'.join(rows) + '\n')
        print(name, sum(not r.startswith('#') for r in rows), 'lines')
