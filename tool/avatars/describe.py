"""Writes catalog.json: one human-readable record per avatar, derived from
its spec so the description always matches the drawing."""
import json, sys

COL = {
    '#f7f5ef': 'white', '#8ec5e8': 'sky-blue', '#24407a': 'indigo', '#e9dcc3': 'cream', '#d9c4a0': 'beige',
    '#b9d8ee': 'pale blue', '#2f5fa8': 'royal blue', '#cfdbe6': 'blue-grey', '#1e2f55': 'navy', '#c9b38a': 'sand',
    '#1f2a44': 'indigo-black', '#1c1c22': 'black', '#efe6d2': 'cream', '#2b3f8c': 'indigo', '#e07a1f': 'saffron',
    '#7d2236': 'burgundy', '#1f9a9a': 'turquoise', '#3f7d4e': 'green', '#9c2f5c': 'raspberry', '#f4f1ea': 'white',
    '#5b3a8c': 'purple', '#3f8fd0': 'blue', '#b83232': 'red', '#6fa83a': 'lime-green', '#e07aa0': 'pink',
    '#e0b020': 'sunflower-yellow', '#1f6f8b': 'teal-blue', '#c75d3a': 'terracotta', '#24345e': 'navy',
    '#d8c4a4': 'beige', '#5f7a3a': 'olive-green', '#c98a94': 'dusty-rose', '#7fb3d8': 'light-blue',
    '#8e7cc3': 'lavender', '#5a3a2a': 'chocolate', '#1f7a7a': 'teal', '#c99a2e': 'mustard', '#8a8f96': 'grey',
    '#b5583a': 'rust', '#3d7ea6': 'steel-blue', '#4a4e69': 'slate', '#e8eef4': 'white', '#3b3b3b': 'charcoal',
    '#2a9d8f': 'teal', '#9b2226': 'crimson', '#7fa6c8': 'chambray', '#264653': 'dark teal', '#6b4f3a': 'brown',
    '#f4a261': 'peach', '#6c757d': 'grey', '#f1e3c8': 'ivory', '#5a189a': 'violet', '#1d3557': 'navy',
    '#1b4332': 'forest-green', '#e9c46a': 'gold', '#b56576': 'mauve', '#e0a526': 'mustard', '#2c3e63': 'navy',
    '#2f7d5b': 'green', '#8c2f39': 'burgundy', '#d8c9b0': 'beige', '#c9a227': 'gold', '#2c2a4a': 'midnight',
    '#ffffff': 'white', '#8a6a3a': 'bronze', '#5a3f22': 'brown', '#c0c6cc': 'silver', '#d4a72c': 'gold',
    '#f2efe9': 'white', '#d9e6f2': 'pale blue',
}
SKIN = {'porcelain': 'Porcelain', 'light': 'Light', 'warm_light': 'Warm light', 'tan': 'Tan', 'olive': 'Olive',
        'brown': 'Brown', 'deep_brown': 'Deep brown', 'dark': 'Dark', 'ebony': 'Ebony'}
OUTFIT = {'tee': 'crew-neck tee', 'hoodie': 'hoodie', 'shirt': 'collared shirt', 'blazer': 'blazer',
          'polo': 'polo shirt', 'abaya': 'abaya'}
HAIR = {'short': 'short hair', 'side_part': 'side-parted hair', 'fade': 'fade', 'curly': 'tight curls',
        'buzz': 'buzz cut', 'receding': 'receding hairline', 'wavy_top': 'wavy top', 'bald': 'bald'}
HCOL = {'black': 'black', 'dark_brown': 'dark brown', 'brown': 'brown', 'auburn': 'auburn', 'grey': 'grey',
        'salt_pepper': 'salt-and-pepper', 'white': 'white', 'blonde': 'blonde'}
BEARD = {'stubble': 'stubble', 'short_full': 'short full beard', 'full': 'full beard', 'long': 'long beard',
         'goatee': 'goatee', 'chinstrap': 'chinstrap beard'}
MUST = {'classic': 'classic moustache', 'thin': 'thin moustache', 'thick': 'thick moustache'}
TURBAN = {'tail': 'turban with the tail over the shoulder', 'low': 'low wrapped turban',
          'litham': 'turban wrapped under the chin (litham)'}
HIJAB = {'classic': 'wrapped hijab draping over the chest', 'short_wrap': 'shoulder-length wrapped hijab',
         'turban_style': 'turban-style head wrap with a high neckline', 'melhfa': 'melhfa'}
PATTERN = {'tiedye': 'tie-dye', 'dots': 'dot', 'stripes': 'striped', 'floral': 'flower'}
EXPR = {'smile': 'closed smile', 'grin': 'wide grin', 'gentle': 'gentle look', 'laugh': 'laughing',
        'smirk': 'playful smirk', 'calm': 'calm look'}
BROW = {'natural': 'natural brows', 'thick': 'thick brows', 'arched': 'arched brows', 'straight': 'straight brows',
        'angled': 'angled brows', 'raised': 'one raised brow'}
EYEC = {'dark': 'dark eyes', 'brown': 'brown eyes', 'hazel': 'hazel eyes', 'green': 'green eyes', 'honey': 'honey eyes'}

MEN = ['Sidi', 'Moussa', 'Ahmed', 'Bakary', 'Yahya', 'Cheikh', 'Ousmane', 'Hamza', 'Mohamed', 'Abdallahi',
       'Brahim', 'Mamadou', 'Ely', 'Isselmou', 'Samba', 'Ethmane', 'Boubacar', 'Khalil', 'Demba', 'Salem',
       'Amadou', 'Mokhtar', 'Idrissa', 'Yacoub', 'Babacar', 'Omar', 'Lamine', 'Sid\'Ahmed', 'Hassan', 'Malick',
       'Zakaria', 'Abdou', 'Ibrahima', 'Tijani', 'Saad', 'Mahfoudh', 'Aliou', 'Habib', 'Karim', 'Bilal']
WOMEN = ['Mariem', 'Khadija', 'Aminata', 'Salma', 'Fatimetou', 'Lalla', 'Zeinabou', 'Mama Toutou', 'Aicha',
         'Vatma', 'Coumba', 'Mounina', 'Hawa', 'Selekha', 'Oumou', 'Tekber', 'Mariama', 'Leila', 'Djeinaba',
         'Nana', 'Halima', 'Khady', 'Meimouna', 'Safiya', 'Ramata', 'Toutou', 'Yasmine', 'Kadiata', 'Nour',
         'Bintou', 'Hindou', 'Rokia', 'Zahra', 'Fatou', 'Mbarka', 'Awa', 'Sara', 'Houda', 'Maimouna', 'Inès']


def c(h):
    return COL.get(h.lower(), h)


def describe(s, name):
    m = s['gender'] == 'm'
    if s.get('outfit') == 'darraa':
        clothing = f"{c(s['outfit_color']).capitalize()} darraa with {c(s['embroidery'])} pocket embroidery"
    elif s.get('hijab') == 'melhfa':
        clothing = f"{c(s['hijab_color']).capitalize()} melhfa with a {PATTERN[s['pattern']]} print"
    elif s.get('outfit') in OUTFIT:
        clothing = f"{c(s['outfit_color']).capitalize()} {OUTFIT[s['outfit']]}"
        if s['outfit'] == 'blazer':
            clothing += f" over a {c(s.get('inner_color', '#f2efe9'))} top"
    elif s.get('hijab') == 'turban_style':
        clothing = f"{c(s.get('outfit_color', '#d8c9b0')).capitalize()} high-neck top"
    else:
        clothing = f"{c(s['hijab_color']).capitalize()} hijab draped over the shoulders"
    extras = []
    if s.get('earrings'):
        extras.append(f"{c(s['earrings'])} earrings")
    if s.get('forehead_jewel'):
        extras.append('gold forehead jewel')
    if s.get('pin'):
        extras.append(f"{c(s['pin'])} hijab pin")
    if extras:
        clothing += '; ' + ', '.join(extras)

    if m:
        parts = []
        if s.get('turban'):
            parts.append(f"{c(s['turban_color'])} {TURBAN[s['turban']]}")
        elif s.get('hair') == 'bald':
            parts.append('bald')
        elif s.get('hair'):
            parts.append(f"{HCOL[s.get('hair_color', 'black')]} {HAIR[s['hair']]}")
        fh = [BEARD[s['beard']]] if s.get('beard') else []
        if s.get('mustache'):
            fh.append(MUST[s['mustache']])
        parts.append(', '.join(fh) if fh else 'clean-shaven')
        hair = '; '.join(parts)
    else:
        hair = f"{c(s['hijab_color'])} {HIJAB[s['hijab']]}"
        if s.get('hijab') == 'melhfa':
            hair += ', hair visible at the hairline' if s.get('hairline') else ', worn over the head'

    feats = [f"{s['face']} face", BROW[s.get('brow', 'natural')], EYEC[s.get('eye', 'dark')], EXPR[s.get('expr', 'smile')]]
    if s.get('kohl'):
        feats.append('kohl-lined eyes')
    if s.get('glasses'):
        feats.append(f"{'round' if s['glasses'] == 'round' else 'rectangular'} glasses")
    if s.get('freckles'):
        feats.append('freckles')
    if s.get('mole'):
        feats.append('beauty mark')
    if s.get('age') == 'older':
        feats.append('older adult with smile lines')
    traditional = s.get('outfit') == 'darraa' or s.get('hijab') == 'melhfa'
    return {
        'id': s['id'],
        'gender': 'men' if m else 'women',
        'name': name,
        'style': 'traditional' if traditional else 'modern',
        'clothing': clothing,
        'skin_tone': SKIN[s['skin']],
        'hair_or_hijab': hair,
        'facial_features': ', '.join(feats),
        'file_svg': f"{s['id']}.svg",
        'file_png': f"{s['id']}.png",
    }


if __name__ == '__main__':
    specs = json.load(open(sys.argv[1]))
    out = []
    for s in specs:
        idx = int(s['id'].split('_')[1]) - 1
        out.append(describe(s, (MEN if s['gender'] == 'm' else WOMEN)[idx]))
    assert len({o['name'] for o in out if o['gender'] == 'men'}) == 40
    assert len({o['name'] for o in out if o['gender'] == 'women'}) == 40
    unknown = {v for o in out for v in (o['clothing'], o['hair_or_hijab']) if '#' in v}
    assert not unknown, unknown
    json.dump(out, open(sys.argv[2], 'w'), indent=1, ensure_ascii=False)
    print(len(out), 'records')
