#!/usr/bin/env python3
"""How loud every step of sound.scd was. sound.py REC.wav START STEPS.txt: START is when the recording began (seconds).
To learn: the recording starts a bit late, so the shift that puts the most attacks on the steps is searched first."""
import sys, wave, array, math, collections
w = wave.open(sys.argv[1]); rate, ch = w.getframerate(), w.getnchannels(); assert w.getsampwidth() == 2
a = array.array('h', w.readframes(w.getnframes())); hop = rate // 200
env, side = [], []
for i in range(0, len(a) - hop * ch, hop * ch):
    s = a[i:i + hop * ch]; env.append(math.sqrt(sum(x * x for x in s) / len(s))); side.append((sum(x * x for x in s[0::2]), sum(x * x for x in s[1::2])))
steps = [l.split() for l in open(sys.argv[3]) if l.startswith('= STEP')]
steps = [(float(s[2]), int(s[3]), s[4], s[5]) for s in steps]; start = float(sys.argv[2])
at = lambda t: int((t - start) * 200)
def rise(d): return sum(env[at(t) + d + 6] - env[at(t) + d - 2] for t, *_ in steps if 2 <= at(t) + d and at(t) + d + 6 < len(env))
shift = max(range(-160, 60), key=rise); print('= recorded s', round(len(env) / 200, 1), 'shift ms', shift * 5, 'loudest', round(max(env)))
table = collections.OrderedDict()
for t, step, name, v in steps:
    i = at(t) + shift; part = env[max(i, 0):i + 22]
    if part: table.setdefault(name, []).append((step, max(part), v, side[max(i, 0):i + 22]))
ref = sorted(x[1] for x in table['none'])[len(table['none']) // 2] or 1
for name, l in table.items():
    print('=', name, '(loudness, and share of the right side)')
    for k in range(0, len(l), 16): print('    ', ' '.join('%d:%.2f' % (s, x / ref) for s, x, v, _ in l[k:k + 16]), '| superglue', l[min(k + 15, len(l) - 1)][2]); print('   R%', ' '.join('%d:%d' % (s, 100 * sum(b for a, b in q) / (sum(a + b for a, b in q) or 1)) for s, x, v, q in l[k:k + 16]))
