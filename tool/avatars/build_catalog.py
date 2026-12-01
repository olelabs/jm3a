"""Builds the full 80-avatar spec list: the 16 approved preview avatars
unchanged, plus 32 men and 32 women. Every new avatar is hand-picked from
rotating trait lists with strides chosen so neighbouring avatars never share
face, skin, hair and expression together; a uniqueness check enforces it."""
import json

preview = json.load(open('preview.json'))

FACES = ['oval', 'round', 'square', 'long', 'heart', 'diamond']
SKINS = ['porcelain', 'light', 'warm_light', 'tan', 'olive', 'brown', 'deep_brown', 'dark', 'ebony']
EXPR = ['smile', 'grin', 'gentle', 'laugh', 'smirk', 'calm']
BROWS = ['natural', 'thick', 'arched', 'straight', 'angled', 'raised']
EYES = ['dark', 'brown', 'hazel', 'dark', 'honey', 'brown', 'green', 'dark']
EYE_STYLE = ['almond', 'round', 'narrow']
NOSES = ['soft', 'wide', 'long', 'button']


def pick(lst, i, stride=1, off=0):
    return lst[(i * stride + off) % len(lst)]


# ------------------------------------------------------------------ men
DARRAA = [  # (robe colour, embroidery)
    ('#f7f5ef', '#c9a227'), ('#8ec5e8', '#ffffff'), ('#24407a', '#e9c46a'),
    ('#e9dcc3', '#8a6a3a'), ('#d9c4a0', '#5a3f22'), ('#b9d8ee', '#24407a'),
    ('#2f5fa8', '#ffffff'), ('#cfdbe6', '#2f5fa8'), ('#1e2f55', '#c0c6cc'),
    ('#f7f5ef', '#2f5fa8'), ('#c9b38a', '#ffffff'), ('#8ec5e8', '#c9a227'),
    ('#e9dcc3', '#24407a'), ('#f7f5ef', '#8a6a3a'),
]
TURBAN = [  # (style, colour) — None = bare head
    ('tail', '#1f2a44'), ('low', '#f7f5ef'), ('litham', '#1c1c22'), (None, None),
    ('tail', '#8ec5e8'), ('low', '#efe6d2'), ('litham', '#f7f5ef'), ('tail', '#2f5fa8'),
    (None, None), ('low', '#1f2a44'), ('tail', '#f7f5ef'), ('litham', '#24407a'),
    ('low', '#c9b38a'), (None, None),
]
MODERN = [  # (outfit, colour)
    ('tee', '#3d7ea6'), ('hoodie', '#4a4e69'), ('shirt', '#e8eef4'), ('blazer', '#3b3b3b'),
    ('polo', '#c75d3a'), ('tee', '#2a9d8f'), ('hoodie', '#9b2226'), ('shirt', '#7fa6c8'),
    ('polo', '#264653'), ('blazer', '#6b4f3a'), ('tee', '#f4a261'), ('hoodie', '#6c757d'),
    ('shirt', '#f1e3c8'), ('polo', '#5a189a'), ('tee', '#1d3557'), ('blazer', '#1b4332'),
    ('hoodie', '#e9c46a'), ('shirt', '#b56576'),
]
M_HAIR = [('short', 'black'), ('fade', 'black'), ('curly', 'black'), ('side_part', 'dark_brown'),
          ('buzz', 'black'), ('receding', 'salt_pepper'), ('wavy_top', 'dark_brown'), ('bald', 'black'),
          ('short', 'brown'), ('curly', 'dark_brown'), ('fade', 'dark_brown'), ('side_part', 'black'),
          ('receding', 'grey'), ('wavy_top', 'black'), ('buzz', 'dark_brown'), ('short', 'auburn'),
          ('bald', 'white'), ('side_part', 'brown')]
M_BEARD = [(None, None), ('short_full', None), ('stubble', None), ('full', 'classic'), ('goatee', 'thin'),
           (None, 'classic'), ('chinstrap', None), ('long', 'thick'), ('stubble', 'thin'),
           (None, 'thick'), ('short_full', 'classic'), ('goatee', None)]

men = []
for i in range(32):
    n = 9 + i
    trad = i < 14
    s = {'id': f'male_{n:03d}', 'gender': 'm',
         'face': pick(FACES, i, 5, 1), 'skin': pick(SKINS, i, 4, 2 + i // 6),
         'expr': pick(EXPR, i, 5, 1), 'brow': pick(BROWS, i, 5, 2),
         'eye': pick(EYES, i, 3), 'eye_style': pick(EYE_STYLE, i, 2), 'nose': pick(NOSES, i, 3, 1)}
    hair, hc = pick(M_HAIR, i, 7, 3)
    beard, must = pick(M_BEARD, i, 5, 2)
    s.update(hair=hair, hair_color=hc)
    if beard:
        s['beard'] = beard
    if must:
        s['mustache'] = must
    if hc in ('grey', 'white', 'salt_pepper') or (beard == 'long'):
        s['age'] = 'older'
        if hc not in ('grey', 'white', 'salt_pepper'):
            s['beard_color'] = 'salt_pepper'
    if trad:
        col, emb = DARRAA[i]
        s.update(outfit='darraa', outfit_color=col, embroidery=emb)
        tb, tc = TURBAN[i]
        if tb:
            s.update(turban=tb, turban_color=tc)
    else:
        o, c = MODERN[i - 14]
        s.update(outfit=o, outfit_color=c)
        if o == 'blazer':
            s['inner_color'] = pick(['#f2efe9', '#d9e6f2', '#1c1c22'], i)
    if i % 5 == 2:
        s['glasses'] = 'round' if i % 2 else 'rect'
        s['glasses_color'] = pick(['#2b2622', '#6b4a2a', '#8a8f96'], i)
    if i % 9 == 4:
        s['freckles'] = True
    if i % 11 == 7:
        s['mole'] = True
    men.append(s)

# ---------------------------------------------------------------- women
MELHFA = [  # (colour, pattern, pattern colour)
    ('#5b3a8c', 'tiedye', '#c9b2f0'), ('#3f8fd0', 'dots', '#d6ebff'), ('#b83232', 'floral', '#ffc2a8'),
    ('#1c1c22', 'dots', '#d4a72c'), ('#6fa83a', 'stripes', '#e3f5c8'), ('#e07aa0', 'tiedye', '#ffe0ec'),
    ('#e0b020', 'floral', '#fff1b8'), ('#1f6f8b', 'tiedye', '#a8e3f0'), ('#7d2236', 'stripes', '#f0b8c4'),
    ('#2b3f8c', 'floral', '#ffd27a'), ('#c75d3a', 'dots', '#ffe3c2'), ('#3f7d4e', 'tiedye', '#bfe6c8'),
    ('#9c2f5c', 'stripes', '#ffd1e3'), ('#f4f1ea', 'dots', '#7fb3d8'),
]
HIJAB = [  # (style, colour, outfit, outfit colour)
    ('classic', '#24345e', None, None), ('short_wrap', '#d8c4a4', 'abaya', '#3b3b3b'),
    ('turban_style', '#5f7a3a', None, '#efe6d2'), ('classic', '#c98a94', None, None),
    ('short_wrap', '#1c1c22', 'blazer', '#8a8f96'), ('classic', '#7fb3d8', None, None),
    ('turban_style', '#1c1c22', None, '#c9a227'), ('short_wrap', '#8e7cc3', 'abaya', '#2c2a4a'),
    ('classic', '#d8c4a4', None, None), ('short_wrap', '#3f7d4e', 'abaya', '#efe6d2'),
    ('classic', '#5a3a2a', None, None), ('turban_style', '#1f7a7a', None, '#f4f1ea'),
    ('short_wrap', '#f4f1ea', 'blazer', '#24345e'), ('classic', '#c99a2e', None, None),
    ('short_wrap', '#7d2236', 'abaya', '#1c1c22'), ('classic', '#8a8f96', None, None),
    ('turban_style', '#b5583a', None, '#d8c4a4'), ('short_wrap', '#efe6d2', 'abaya', '#6b4f3a'),
]
W_HAIR = ['black', 'dark_brown', 'black', 'brown', 'dark_brown', 'auburn']
JEWEL = ['#d4a72c', '#c0c6cc', '#d4a72c', None]

women = []
for i in range(32):
    n = 9 + i
    melhfa = i < 14
    s = {'id': f'female_{n:03d}', 'gender': 'f',
         'face': pick(FACES, i, 5, 3), 'skin': pick(SKINS, i, 4, 5),
         'expr': pick(EXPR, i, 5, 3), 'brow': pick(['natural', 'arched', 'thick', 'straight', 'angled'], i, 3, 1),
         'eye': pick(EYES, i, 3, 2), 'eye_style': pick(EYE_STYLE, i, 2, 1), 'nose': pick(NOSES, i, 3, 2)}
    if melhfa:
        c, pat, pc = MELHFA[i]
        s.update(hijab='melhfa', hijab_color=c, pattern=pat, pattern_color=pc, outfit='melhfa_body')
        if i % 2 == 0:
            s.update(hairline=True, hair_color=pick(W_HAIR, i, 1))
        j = pick(JEWEL, i, 1)
        if j:
            s['earrings'] = j
        if i % 5 == 3:
            s['forehead_jewel'] = '#d4a72c'
        if i % 3 != 1:
            s['kohl'] = True
    else:
        hj, c, o, oc = HIJAB[i - 14]
        s.update(hijab=hj, hijab_color=c)
        if o:
            s['outfit'] = o
        if oc:
            s['outfit_color'] = oc
        if o == 'blazer':
            s['inner_color'] = '#f4f1ea'
        if hj == 'classic' and i % 3 == 0:
            s['pin'] = pick(['#d4a72c', '#c0c6cc', '#e07aa0'], i)
        if i % 4 == 1:
            s['kohl'] = True
    if i % 5 == 4:
        s['glasses'] = 'round' if i % 2 else 'rect'
        s['glasses_color'] = pick(['#2b2622', '#7d2236', '#8a6a4a'], i)
    if i % 7 == 5:
        s['freckles'] = True
    if i % 8 == 6:
        s['mole'] = True
    if i in (6, 21, 29):
        s['age'] = 'older'
    women.append(s)

allspecs = [s for s in preview if s['gender'] == 'm'] + men + [s for s in preview if s['gender'] == 'f'] + women
assert len(allspecs) == 80
key = lambda s: (s['gender'], s['face'], s['skin'], s.get('hair'), s.get('hijab'), s.get('hijab_color'), s.get('expr'), s.get('beard'))
keys = [key(s) for s in allspecs]
assert len(set(keys)) == 80, 'duplicate look'
ids = [s['id'] for s in allspecs]
assert len(set(ids)) == 80
json.dump(allspecs, open('specs.json', 'w'), indent=1)
from collections import Counter
for g in 'mf':
    sub = [s for s in allspecs if s['gender'] == g]
    print(g, len(sub), 'skins', dict(Counter(s['skin'] for s in sub)))
    print('  faces', dict(Counter(s['face'] for s in sub)), 'expr', dict(Counter(s['expr'] for s in sub)))
    if g == 'm':
        print('  darraa', sum(s['outfit'] == 'darraa' for s in sub), 'turban', sum(bool(s.get('turban')) for s in sub))
    else:
        print('  hijab', dict(Counter(s['hijab'] for s in sub)))
