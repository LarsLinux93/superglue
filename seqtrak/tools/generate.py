#!/usr/bin/env python3
"""Build seqtrak/data/ and ADDRESSES.md from the seqtrak-editor spec.

    python3 seqtrak/tools/generate.py /path/to/seqtrak-editor

Only documented parameters come from here. data/live.tsv is written by hand.
"""
import json, re, sys
from pathlib import Path

spec = Path(sys.argv[1]) / 'spec'
out = Path(__file__).resolve().parent.parent
load = lambda name: json.loads((spec / name).read_text())

# block: (OSC path, prefix dropped from the parameter ids, effect slot)
BLOCKS = {
    'system_general': ('system', '', ''),
    'project_general': ('project', '', ''),
    'send_reverb': ('reverb', 'reverb_', 'send'),
    'send_delay': ('delay', 'variation_', 'send'),
    'master_effect': ('master_effect/{n}', 'master_effect_', 'master'),
    'master_eq': ('master_eq', 'eq_', ''),
    'ad_insertion_a': ('audio_in/insertion_a', 'insertion_a_', 'single'),
    'ad_insertion_b': ('audio_in/insertion_b', 'insertion_b_', 'single'),
    'ad_general': ('audio_in', 'a_d_part_', ''),
    'usb_audio_input': ('usb_in', 'usb_part_', ''),
    'scale': ('scale', '', ''),
    'track_general': ('track/{p}', '', ''),
    'chord_notes_1_4': ('track/{p}/chord', '', ''),
    'chord_notes_5_8': ('track/{p}/chord', '', ''),
    'sound_name': ('track/{p}/sound', 'sound_', ''),
    'sound_general': ('track/{p}/sound', '', ''),
    'sound_insertion_a': ('track/{p}/sound/insertion_a', 'insertion_a_', 'single'),
    'sound_insertion_b': ('track/{p}/sound/insertion_b', 'insertion_b_', 'single'),
    'sound_lfo': ('track/{p}/sound/lfo', 'lfo_', ''),
    'sound_arpeggiator': ('track/{p}/sound/arpeggiator', 'arp_', ''),
    'awm_element_osc': ('track/{p}/element/{e}', '', ''),
    'awm_element_filter': ('track/{p}/element/{e}', '', ''),
    'dx_common': ('dx', '', ''),
    'dx_operator': ('dx/operator/{o}', '', ''),
    'sampler_sample': ('sampler/pad/{e}', '', ''),
}
READ_ONLY = {'system_general'}
SETTABLE = {'/seqtrak/system/record_quantize_value'}  # the exception: the Quantize button sets it
SHOWN = {'n': -2}  # master effects are 3..6 in the address and 1..4 on the device; the rest count from 0
PARTS = {'drum': range(0, 7), 'synth': (7, 8), 'dx': (9,), 'sampler': (10,)}


def clean(text):
    text = ' '.join(str(text).split())
    assert '|' not in text, text
    return text


def value(v, raw_range, allowed=None):
    """min, max, kind, scale, offset, unit, table, labels, allowed: one description for every kind of value."""
    v = v or {'kind': 'raw'}
    kind, lo, hi = v['kind'], *(raw_range or (0, 16383))
    labels = dict(v.get('special', {}))
    if kind == 'enum':
        labels.update(v.get('map') or {lo + i: l for i, l in enumerate(v['labels'])})
    if kind not in ('number', 'enum', 'note', 'pan', 'balance', 'table', 'string', 'effect_type', 'effect_param'):
        kind = 'raw'
    unit = f"{v['left']},{v['right']}" if kind == 'balance' else v.get('unit', '')
    if kind == 'table':
        used.add(v['table'])
    return [lo, hi, kind, v.get('scale', 1), v.get('offset', 0), unit, v.get('table', ''),
            '|'.join(f'{k}={clean(l)}' for k, l in labels.items()),
            '|'.join(f'{a}-{b}' for a, b in allowed or [])]


def write(name, header, rows):
    text = f'# {header}\n' + ''.join('\t'.join(map(str, r)) + '\n' for r in rows)
    (out / 'data' / name).write_text(text)
    print(name, len(rows))


used, rows, ids, doc, count = set(), [], {}, [], 0
for b in load('address_map.json')['blocks']:
    path, prefix, slot = BLOCKS[b['id']]
    a = b['address']
    doc.append((b['title'], path, []))
    for p in b['params']:
        name = p['id'][len(prefix):] if prefix and p['id'].startswith(prefix) else p['id']
        name = re.sub(r'^parameter_?(\d+)$', r'parameter/\1', name)
        full = f'/seqtrak/{path}/{name}'
        assert full not in ids, full
        ids[full] = 1
        ids[f"{b['id']}.{p['id']}"] = full
        index = {k: list(v['values']) for k, v in b['index'].items()}
        skip = {x for g in p.get('availability', {}).get('not_for', []) for x in PARTS[g]}
        only = p.get('availability', {}).get('only_for')
        if only:
            skip |= set(range(11)) - {x for g in only for x in PARTS[g]}
        if 'p' in index:
            index['p'] = [x for x in index['p'] if x not in skip]
        variants = [index]
        if b['id'].startswith('awm_') and 10 in index['p']:  # the sampler has 7 elements, the others 8
            variants = [{**index, 'p': [x for x in index['p'] if x != 10]}, {'p': [10], 'e': list(range(7))}]
        shifts = {v['var'] if 'var' in v else v['name']: v.get('shift', 0) for v in a['mid']['vars']}
        desc = value(p['values'], p['range'], p.get('allowed'))
        effect = p['values'].get('param_no', 0)
        for v in variants:
            if not all(v.values()):
                continue
            var = '|'.join(f"{k},{1 << shifts[k]},{SHOWN.get(k, 1)},"
                           + ';'.join(map(str, xs)) for k, xs in v.items())
            rows.append([full, a['high'], a['mid']['const'], var, a['low'] + p['offset'], p['size'], p['encoding'],
                         'r' if b['id'] in READ_ONLY and full not in SETTABLE else 'rw', slot, effect] + desc)
            n = 1
            for xs in v.values():
                n *= len(xs)
            count += n
        doc[-1][2].append((full, desc, p))

write('parameters.tsv', 'path high mid vars(name,step,shown offset,values) low size encoding access slot effect-parameter '
      'min max kind scale offset unit table labels allowed', rows)

# Effects: which types fit which slot, and what their parameters mean.
types, lists = [], load('tables/effect_params.json')['lists']
for t in load('tables/effect_types.json')['types']:
    fits = [k for k, ok in t['assignable'].items() if ok]
    pl = t['param_list']
    types.append([t['msb'] << 7 | t['lsb'], clean(t['name']), '|'.join(fits), pl.get('single_master', -1), pl.get('send', -1)])
write('effect_types.tsv', 'raw name slots list(single, master) list(send)', types)
write('effect_parameters.tsv', 'list number name min max kind scale offset unit table labels allowed sliders(1-3)',
      [[i, p['no'], clean(p['name'])] + value(p.get('values'), p['raw_range'], p.get('allowed')) + [';'.join(map(str, p.get('default_slider') or []))]
       for i, l in enumerate(lists) for p in l['params']])

# Labels of the tables that are used above.
labels = []
for name in sorted(used):
    if name.startswith('effect_data_assign/'):
        t = next(t for t in load('tables/effect_data_assign_tables.json')['tables'] if t['id'] == int(name.split('/')[1]))
        labels += [[name, e['raw'], clean(e['label'])] for e in t['entries']]
    elif name in ('eq2band_freq', 'eq3band_freq'):
        t = next(t for t in load('tables/eq_frequency_tables.json')['tables'] if t['id'] == name)
        labels += [[name, e['raw'], clean(e['label']) + ' Hz'] for e in t['entries']]
    elif name == 'waves':
        labels += [[name, w['no'], clean(w['name'])] for w in load('tables/waves.json')['waves']]
    elif name == 'arp_presets':
        labels += [[name, w['no'] - 1, clean(w['name'])] for w in load('tables/arp_presets.json')['presets']]
    elif name == 'lfo_destinations':
        labels += [[name, w['no'], clean(w['name'])] for w in load('tables/lfo_destinations.json')['destinations']]
    else:
        sys.exit(f'unknown table {name}')
write('labels.tsv', 'table raw label', labels)

# Knobs on the device send Control Changes. Some equal one parameter ("="), the others make us read a page again ("?").
tracks = {'all': range(11), **PARTS}
controls = []
REREAD = {20: 'track/{p}/sound', 21: 'track/{p}/sound', 25: 'track/{p}/sound', 28: 'track/{p}/sound', 29: 'track/{p}/sound',
          75: 'track/{p}/sound', 102: 'master_effect/1', 103: 'master_effect/1', 104: 'master_effect/1', 105: 'master_effect/2',
          106: 'master_effect/3', **dict.fromkeys((107, 108, 109), 'track/{p}/sound/insertion_a'),
          **dict.fromkeys((110, 111, 112), 'reverb'), **dict.fromkeys((113, 114, 115), 'delay')}
for c in load('midi.json')['control_changes']:
    if not c['transmit'] or c['cc'] in (0, 32):
        continue
    groups = [0] if c['tracks'] == 'channel 1' else sorted({x for g in ([c['tracks']] if c['tracks'] == 'all' else c['tracks']) for x in tracks[g]})
    path, how = (ids[c['sysex_equivalent']], '=') if 'sysex_equivalent' in c else ('/seqtrak/' + REREAD[c['cc']], '?')
    controls += [[c['cc'], x, how, path.replace('{p}', str(x + 1))] for x in groups]
write('controls.tsv', 'cc channel(0-based) =parameter/?page path', controls)

# The list to look things up in while building a TouchOSC page.
md = ['# SEQTRAK addresses', '', 'Generated by `tools/generate.py`. `{p}` is the track 1-11, `{e}` the element or pad, `{o}` the operator, '
      '`{n}` the master effect 1-4. Names and values come from Yamaha\'s SEQTRAK Data List.', '']
for title, path, ps in doc:
    md += [f'## {title}', '', '| Address | Range | Meaning |', '|---|---|---|']
    for full, d, p in ps:
        lo, hi, kind, scale, offset, unit, table, labs, _ = d
        what = {'number': f'{lo * scale + offset:g} to {hi * scale + offset:g} {unit}'.strip(), 'effect_param': 'depends on the effect type',
                'effect_type': 'effect type', 'table': f'table {table}'}.get(kind, kind)
        if labs and len(labs) < 160:
            what += ': ' + labs.replace('|', ', ') if kind != 'enum' else ''
            what = labs.replace('|', ', ') if kind == 'enum' else what
        md.append(f"| `{full}` | {'' if kind == 'effect_type' else f'{lo} to {hi}'} | {what} |")
    md.append('')
(out / 'ADDRESSES.md').write_text('\n'.join(md))
print('addresses in total', count)
