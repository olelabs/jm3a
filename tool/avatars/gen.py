"""Jma3a avatar generator — original flat-cartoon portraits as SVG.

512x512, transparent background, head-and-shoulders, one shared rig so the
whole collection has the same framing, proportions, line weight and lighting.
"""
import json, os, sys

W = 512
CX = 256

# ---------------------------------------------------------------- colours
def _rgb(h):
    h = h.lstrip('#')
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]

def _hex(c):
    return '#%02x%02x%02x' % tuple(max(0, min(255, round(v))) for v in c)

def dk(h, f=0.25):
    return _hex([v * (1 - f) for v in _rgb(h)])

def lt(h, f=0.25):
    return _hex([v + (255 - v) * f for v in _rgb(h)])

def mix(a, b, t):
    ca, cb = _rgb(a), _rgb(b)
    return _hex([ca[i] + (cb[i] - ca[i]) * t for i in range(3)])

SKIN = {
    'porcelain': '#f6d7c3', 'light': '#eec3a3', 'warm_light': '#e3ab84',
    'tan': '#c98c62', 'olive': '#b98258', 'brown': '#9a6440',
    'deep_brown': '#7a4a2e', 'dark': '#5c3620', 'ebony': '#45281a',
}
HAIR = {
    'black': '#1d1714', 'dark_brown': '#3b2518', 'brown': '#6b4228',
    'auburn': '#8a3d22', 'grey': '#9c9a98', 'salt_pepper': '#5f5b58',
    'white': '#e4e0da', 'blonde': '#c59a55',
}
EYE = {'dark': '#2a1a12', 'brown': '#5a3518', 'hazel': '#7a5a2a',
       'green': '#4f6f3a', 'honey': '#8a5a20'}

LINE_W = 5


def ol(fill, f=0.5):
    """outline colour for a fill: same hue, much darker (polished, not black)"""
    return dk(fill, f)

# ------------------------------------------------------------------ face
FACES = {
    #        cheek w, jaw w, chin y, chin w, top y
    'oval':   (196, 150, 342, 64, 112),
    'round':  (210, 178, 334, 96, 116),
    'square': (200, 186, 338, 118, 114),
    'long':   (184, 140, 352, 62, 104),
    'heart':  (206, 128, 340, 40, 112),
    'diamond': (204, 140, 346, 50, 110),
}


def face_path(shape):
    w, j, cy, cw, top = FACES[shape]
    hw, hj, hc = w / 2, j / 2, cw / 2
    return (f"M{CX},{top} "
            f"C{CX + hw * 0.92},{top} {CX + hw},{top + 55} {CX + hw},{226} "
            f"C{CX + hw},{262} {CX + hj + 8},{290} {CX + hj},{302} "
            f"C{CX + hj - 14},{cy - 14} {CX + hc + 6},{cy} {CX},{cy} "
            f"C{CX - hc - 6},{cy} {CX - hj + 14},{cy - 14} {CX - hj},{302} "
            f"C{CX - hj - 8},{290} {CX - hw},{262} {CX - hw},{226} "
            f"C{CX - hw},{top + 55} {CX - hw * 0.92},{top} {CX},{top} Z")


class A:
    """one avatar"""

    def __init__(self, s):
        self.s = s
        self.out = []
        self.defs = []
        self.uid = s['id']
        self.skin = SKIN[s['skin']]
        self.w, self.j, self.cy, self.cw, self.top = FACES[s['face']]

    def add(self, x):
        self.out.append(x)

    # ------------------------------------------------------------- body
    def body(self):
        s = self.s
        kind = s.get('outfit', 'hijab_body' if s['gender'] == 'f' else 'tee')
        col = s.get('outfit_color', '#3d5a80')
        o = ol(col, 0.45)
        sk = self.skin
        # neck
        nw = 74 if s['gender'] == 'm' else 64
        self.add(f'<path d="M{CX - nw / 2},300 L{CX - nw / 2 - 4},392 Q{CX},418 {CX + nw / 2 + 4},392 L{CX + nw / 2},300 Z" fill="{sk}" stroke="{ol(sk)}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        self.add(f'<path d="M{CX - nw / 2},318 Q{CX},356 {CX + nw / 2},318 L{CX + nw / 2},300 L{CX - nw / 2},300 Z" fill="{dk(sk, 0.18)}"/>')
        if kind in ('darraa',):
            return self.darraa(col)
        if kind == 'melhfa_body':
            return
        if kind == 'hijab_body':
            if s.get('hijab') == 'turban_style':
                top = s.get('outfit_color', '#d9cfc0')
                to = ol(top, 0.4)
                self.add(f'<path d="M40,512 C44,440 92,404 168,392 L{CX - 48},380 L{CX + 48},380 L344,392 C420,404 468,440 472,512 Z" fill="{top}" stroke="{to}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
                # high, soft collar covering the neck
                self.add(f'<path d="M{CX - 44},298 C{CX - 50},340 {CX - 56},372 {CX - 60},392 Q{CX},410 {CX + 60},392 C{CX + 56},372 {CX + 50},340 {CX + 44},298 Q{CX},314 {CX - 44},298 Z" fill="{dk(top, 0.06)}" stroke="{to}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
                for y in (330, 356):
                    self.add(f'<path d="M{CX - 46},{y} Q{CX},{y + 14} {CX + 46},{y}" fill="none" stroke="{dk(top, 0.16)}" stroke-width="3.5" stroke-linecap="round"/>')
            return
        shoulders = f"M40,512 C44,440 92,404 168,392 L{CX - 40},384 Q{CX},404 {CX + 40},384 L344,392 C420,404 468,440 472,512 Z"
        if kind == 'tee':
            self.add(f'<path d="{shoulders}" fill="{col}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX - 44},385 Q{CX},428 {CX + 44},385" fill="none" stroke="{o}" stroke-width="{LINE_W}" stroke-linecap="round"/>')
            self.add(f'<path d="M{CX - 50},388 Q{CX},440 {CX + 50},388" fill="none" stroke="{dk(col, 0.15)}" stroke-width="7" stroke-linecap="round"/>')
        elif kind == 'hoodie':
            self.add(f'<path d="{shoulders}" fill="{col}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX - 92},392 C{CX - 70},452 {CX + 70},452 {CX + 92},392 C{CX + 60},372 {CX - 60},372 {CX - 92},392 Z" fill="{dk(col, 0.12)}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            for dx in (-22, 22):
                self.add(f'<path d="M{CX + dx},428 L{CX + dx * 1.15},486" stroke="{lt(col, 0.6)}" stroke-width="5" stroke-linecap="round"/>')
                self.add(f'<circle cx="{CX + dx * 1.15}" cy="490" r="5" fill="{lt(col, 0.6)}"/>')
        elif kind == 'shirt':
            self.add(f'<path d="{shoulders}" fill="{col}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX - 42},384 L{CX},440 L{CX + 42},384" fill="{self.skin}" stroke="none"/>')
            self.add(f'<path d="M{CX - 46},380 L{CX - 62},420 L{CX - 18},430 L{CX},446 Z" fill="{lt(col, 0.18)}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX + 46},380 L{CX + 62},420 L{CX + 18},430 L{CX},446 Z" fill="{lt(col, 0.18)}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX},446 L{CX},512" stroke="{o}" stroke-width="3"/>')
            for y in (468, 496):
                self.add(f'<circle cx="{CX + 7}" cy="{y}" r="4" fill="{lt(col, 0.5)}" stroke="{o}" stroke-width="1.5"/>')
        elif kind == 'blazer':
            tee = s.get('inner_color', '#f2efe9')
            self.add(f'<path d="{shoulders}" fill="{col}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX - 48},386 L{CX - 30},512 L{CX + 30},512 L{CX + 48},386 Q{CX},410 {CX - 48},386 Z" fill="{tee}" stroke="{ol(tee, 0.3)}" stroke-width="3"/>')
            self.add(f'<path d="M{CX - 50},384 L{CX - 86},430 L{CX - 60},440 L{CX - 30},512" fill="{dk(col, 0.1)}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX + 50},384 L{CX + 86},430 L{CX + 60},440 L{CX + 30},512" fill="{dk(col, 0.1)}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        elif kind == 'abaya':
            trim = s.get('trim', lt(col, 0.45))
            self.add(f'<path d="{shoulders}" fill="{col}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            for dx in (-26, 26):
                self.add(f'<path d="M{CX + dx},420 L{CX + dx * 1.2},512" stroke="{trim}" stroke-width="6" stroke-linecap="round"/>')
            for x1, x2 in ((110, 126), (402, 386)):
                self.add(f'<path d="M{x1},440 Q{(x1 + x2) / 2},476 {x2},512" fill="none" stroke="{dk(col, 0.14)}" stroke-width="4" stroke-linecap="round"/>')
        elif kind == 'polo':
            self.add(f'<path d="{shoulders}" fill="{col}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX - 40},386 L{CX - 70},410 L{CX - 30},420 L{CX},430 L{CX + 30},420 L{CX + 70},410 L{CX + 40},386" fill="{lt(col, 0.1)}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX},428 L{CX},470" stroke="{o}" stroke-width="3"/>')
            self.add(f'<circle cx="{CX + 7}" cy="448" r="3.5" fill="{lt(col, 0.6)}"/>')

    def darraa(self, col):
        o = ol(col, 0.42)
        emb = self.s.get('embroidery', '#e9c46a')
        under = self.s.get('inner_color', '#f7f5ef')
        # wide, flowing robe: broader shoulders than modern clothes
        self.add(f'<path d="M18,512 C26,436 86,398 172,388 L{CX - 46},380 Q{CX},398 {CX + 46},380 L340,388 C426,398 486,436 494,512 Z" fill="{col}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        # soft fabric folds
        for x1, x2 in ((96, 120), (150, 164), (416, 392), (362, 348)):
            self.add(f'<path d="M{x1},{430 if x1 < 200 or x1 > 400 else 412} Q{(x1 + x2) / 2},470 {x2},512" fill="none" stroke="{dk(col, 0.12)}" stroke-width="4" stroke-linecap="round"/>')
        # deep neck opening with the white under-shirt
        self.add(f'<path d="M{CX - 46},382 Q{CX - 36},450 {CX},470 Q{CX + 36},450 {CX + 46},382 Q{CX},398 {CX - 46},382 Z" fill="{under}" stroke="{ol(under, 0.3)}" stroke-width="3"/>')
        self.add(f'<path d="M{CX - 46},382 Q{CX - 36},450 {CX},470 Q{CX + 36},450 {CX + 46},382" fill="none" stroke="{emb}" stroke-width="5" stroke-linecap="round"/>')
        # classic embroidered chest pocket (left chest of the wearer = image right)
        px, py = 316, 430
        self.add(f'<path d="M{px},{py} L{px + 58},{py - 4} L{px + 62},{py + 52} Q{px + 31},{py + 66} {px + 2},{py + 54} Z" fill="{dk(col, 0.05)}" stroke="{emb}" stroke-width="3.5" stroke-linejoin="round"/>')
        self.add(f'<path d="M{px + 10},{py + 14} q10,-12 20,0 t20,0 M{px + 12},{py + 30} q9,10 18,0 t18,0 M{px + 20},{py + 44} q10,8 20,0" fill="none" stroke="{emb}" stroke-width="2.6" stroke-linecap="round"/>')
        # embroidery line running down from the neck
        self.add(f'<path d="M{CX},470 L{CX},512" stroke="{emb}" stroke-width="4"/>')
        for y in (482, 498):
            self.add(f'<path d="M{CX - 9},{y} q9,-9 18,0" fill="none" stroke="{emb}" stroke-width="2.5"/>')

    # ------------------------------------------------------------- head
    def ears(self):
        sk = self.skin
        hw = self.w / 2
        for side in (-1, 1):
            x = CX + side * (hw - 4)
            self.add(f'<path d="M{x},{214} C{x + side * 30},{200} {x + side * 34},{262} {x + side * 2},{268} Z" fill="{sk}" stroke="{ol(sk)}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{x + side * 6},{226} C{x + side * 20},{222} {x + side * 20},{252} {x + side * 6},{254}" fill="none" stroke="{dk(sk, 0.22)}" stroke-width="4" stroke-linecap="round"/>')
            if self.s.get('earrings'):
                ec = self.s['earrings']
                self.add(f'<circle cx="{x + side * 10}" cy="276" r="7" fill="{ec}" stroke="{dk(ec, 0.4)}" stroke-width="2"/>')
                self.add(f'<path d="M{x + side * 10},283 l-6,14 h12 z" fill="{ec}" stroke="{dk(ec, 0.4)}" stroke-width="2" stroke-linejoin="round"/>')

    def head(self):
        sk = self.skin
        fp = face_path(self.s['face'])
        self.defs.append(f'<clipPath id="face-{self.uid}"><path d="{fp}"/></clipPath>')
        self.add(f'<path d="{fp}" fill="{sk}" stroke="{ol(sk)}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        # soft lighting: shade on the image-right side of the face, light on the left
        self.add(f'<g clip-path="url(#face-{self.uid})">'
                 f'<ellipse cx="{CX + self.w * 0.55}" cy="250" rx="{self.w * 0.32}" ry="160" fill="{dk(sk, 0.12)}" opacity="0.7"/>'
                 f'<ellipse cx="{CX - 46}" cy="196" rx="44" ry="30" fill="{lt(sk, 0.25)}" opacity="0.55"/>'
                 f'</g>')

    def cheeks(self):
        if self.s.get('blush', self.s['gender'] == 'f'):
            c = mix(self.skin, '#e2645a', 0.35)
            for side in (-1, 1):
                self.add(f'<ellipse cx="{CX + side * 58}" cy="276" rx="20" ry="11" fill="{c}" opacity="0.45"/>')
        if self.s.get('freckles'):
            fc = dk(self.skin, 0.3)
            for (x, y) in ((-60, 262), (-48, 268), (-66, 272), (52, 264), (62, 270), (46, 272)):
                self.add(f'<circle cx="{CX + x}" cy="{y}" r="2.2" fill="{fc}"/>')
        if self.s.get('mole'):
            self.add(f'<circle cx="{CX + 44}" cy="298" r="3.2" fill="{dk(self.skin, 0.55)}"/>')
        if self.s.get('age') == 'older':
            lc = dk(self.skin, 0.3)
            for side in (-1, 1):
                self.add(f'<path d="M{CX + side * 70},218 q{side * 8},6 {side * 14},2 M{CX + side * 70},226 q{side * 8},6 {side * 14},4" fill="none" stroke="{lc}" stroke-width="2.4" stroke-linecap="round"/>')
                self.add(f'<path d="M{CX + side * 34},272 q{side * 10},14 {side * 6},30" fill="none" stroke="{lc}" stroke-width="2.6" stroke-linecap="round"/>')
            self.add(f'<path d="M{CX - 30},150 q30,-6 60,0 M{CX - 22},162 q22,-4 44,0" fill="none" stroke="{lc}" stroke-width="2.2" stroke-linecap="round" opacity="0.8"/>')

    def eyes(self):
        s = self.s
        ey = 230
        gap = 42
        ic = EYE[s.get('eye', 'dark')]
        line = '#2a1b14'
        style = s.get('eye_style', 'almond')
        expr = s.get('expr', 'smile')
        for side in (-1, 1):
            x = CX + side * gap
            if expr == 'laugh':
                self.add(f'<path d="M{x - 17},{ey + 3} Q{x},{ey - 13} {x + 17},{ey + 3}" fill="none" stroke="{line}" stroke-width="5" stroke-linecap="round"/>')
                continue
            rx, ry = (18, 11) if style == 'almond' else (16, 13) if style == 'round' else (19, 8.5)
            self.add(f'<path d="M{x - rx},{ey} Q{x},{ey - ry * 1.6} {x + rx},{ey} Q{x},{ey + ry * 1.25} {x - rx},{ey} Z" fill="#fbf8f4" stroke="{line}" stroke-width="2"/>')
            look = s.get('look', 0)
            self.add(f'<circle cx="{x + look}" cy="{ey}" r="{ry * 0.92}" fill="{ic}"/>')
            self.add(f'<circle cx="{x + look}" cy="{ey}" r="{ry * 0.45}" fill="#120a06"/>')
            self.add(f'<circle cx="{x + look - 3}" cy="{ey - 3.5}" r="2.8" fill="#ffffff"/>')
            # upper lid: the heavier line
            self.add(f'<path d="M{x - rx - 2},{ey + 1} Q{x},{ey - ry * 1.7} {x + rx + 2},{ey + 1}" fill="none" stroke="{line}" stroke-width="4.2" stroke-linecap="round"/>')
            if s['gender'] == 'f':
                ox = x + side * (rx + 1)
                self.add(f'<path d="M{ox},{ey - 1} l{side * 7},-6 M{ox - side * 5},{ey - 6} l{side * 6},-7" stroke="{line}" stroke-width="2.8" stroke-linecap="round"/>')
                if s.get('kohl'):
                    self.add(f'<path d="M{x - rx},{ey + 2} Q{x},{ey + ry * 1.3} {x + rx + 4},{ey - 1}" fill="none" stroke="{line}" stroke-width="2.4" stroke-linecap="round"/>')
            if expr in ('gentle', 'calm'):
                # relaxed lid over the top of the iris
                self.add(f'<path d="M{x - rx},{ey - 1} Q{x},{ey - ry * 1.15} {x + rx},{ey - 1} Q{x},{ey - ry * 1.7} {x - rx},{ey - 1} Z" fill="{self.skin}" stroke="none"/>')
                self.add(f'<path d="M{x - rx - 2},{ey} Q{x},{ey - ry * 1.15} {x + rx + 2},{ey}" fill="none" stroke="{line}" stroke-width="4.2" stroke-linecap="round"/>')

    def brows(self):
        s = self.s
        b = s.get('brow', 'natural')
        c = HAIR.get(s.get('brow_color') or s.get('hair_color', 'black'), '#1d1714')
        if s.get('hair_color') in ('grey', 'white', 'salt_pepper'):
            c = mix(c, '#3a3a3a', 0.3)
        y = 196
        for side in (-1, 1):
            x = CX + side * 42
            if b == 'thick':
                d = f"M{x - side * 26},{y + 6} Q{x},{y - 12} {x + side * 26},{y + 2} L{x + side * 24},{y + 9} Q{x},{y - 2} {x - side * 24},{y + 13} Z"
                self.add(f'<path d="{d}" fill="{c}" stroke="{c}" stroke-width="2" stroke-linejoin="round"/>')
            elif b == 'arched':
                self.add(f'<path d="M{x - side * 24},{y + 8} Q{x + side * 2},{y - 14} {x + side * 25},{y + 4}" fill="none" stroke="{c}" stroke-width="6" stroke-linecap="round"/>')
            elif b == 'straight':
                self.add(f'<path d="M{x - side * 24},{y + 4} L{x + side * 24},{y + 1}" fill="none" stroke="{c}" stroke-width="8" stroke-linecap="round"/>')
            elif b == 'angled':
                self.add(f'<path d="M{x - side * 24},{y + 9} L{x + side * 8},{y - 4} L{x + side * 25},{y + 3}" fill="none" stroke="{c}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>')
            elif b == 'raised':
                lift = -8 if side == 1 else 0
                self.add(f'<path d="M{x - side * 24},{y + 6 + lift} Q{x},{y - 10 + lift} {x + side * 25},{y + 2 + lift}" fill="none" stroke="{c}" stroke-width="6.5" stroke-linecap="round"/>')
            else:
                self.add(f'<path d="M{x - side * 24},{y + 6} Q{x},{y - 8} {x + side * 25},{y + 3}" fill="none" stroke="{c}" stroke-width="6.5" stroke-linecap="round"/>')

    def nose(self):
        sk = self.skin
        n = self.s.get('nose', 'soft')
        c = dk(sk, 0.32)
        if n == 'wide':
            self.add(f'<path d="M{CX - 18},270 Q{CX - 26},282 {CX - 12},284 Q{CX},290 {CX + 12},284 Q{CX + 26},282 {CX + 18},270" fill="none" stroke="{c}" stroke-width="4" stroke-linecap="round"/>')
        elif n == 'long':
            self.add(f'<path d="M{CX - 2},236 Q{CX + 10},266 {CX + 8},278 Q{CX + 2},286 {CX - 10},282" fill="none" stroke="{c}" stroke-width="4" stroke-linecap="round"/>')
        elif n == 'button':
            self.add(f'<path d="M{CX - 11},276 Q{CX},286 {CX + 11},276" fill="none" stroke="{c}" stroke-width="4" stroke-linecap="round"/>')
        else:
            self.add(f'<path d="M{CX - 2},246 Q{CX + 8},268 {CX + 6},276 Q{CX},284 {CX - 12},279" fill="none" stroke="{c}" stroke-width="4" stroke-linecap="round"/>')
        self.add(f'<ellipse cx="{CX - 8}" cy="262" rx="5" ry="10" fill="{lt(sk, 0.3)}" opacity="0.55"/>')

    def mouth(self):
        s = self.s
        e = s.get('expr', 'smile')
        lip = s.get('lip') or (mix(self.skin, '#b8505a', 0.45) if s['gender'] == 'f' else dk(self.skin, 0.25))
        line = '#3a2018'
        y = 306
        if e in ('grin', 'laugh'):
            self.add(f'<path d="M{CX - 34},{y - 4} Q{CX},{y - 2} {CX + 34},{y - 4} Q{CX + 26},{y + 30} {CX},{y + 30} Q{CX - 26},{y + 30} {CX - 34},{y - 4} Z" fill="#6b2a26" stroke="{line}" stroke-width="3.6" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX - 30},{y - 2} Q{CX},{y} {CX + 30},{y - 2} L{CX + 27},{y + 8} Q{CX},{y + 11} {CX - 27},{y + 8} Z" fill="#fbf8f2"/>')
            self.add(f'<path d="M{CX - 16},{y + 24} Q{CX},{y + 16} {CX + 16},{y + 24} Q{CX},{y + 30} {CX - 16},{y + 24} Z" fill="#d9746c"/>')
        elif e == 'smirk':
            self.add(f'<path d="M{CX - 24},{y + 4} Q{CX + 4},{y + 12} {CX + 28},{y - 6}" fill="none" stroke="{line}" stroke-width="4.5" stroke-linecap="round"/>')
            self.add(f'<path d="M{CX + 28},{y - 6} q4,-2 5,-6" fill="none" stroke="{line}" stroke-width="3" stroke-linecap="round"/>')
        elif e in ('gentle', 'calm'):
            self.add(f'<path d="M{CX - 22},{y} Q{CX},{y + 12} {CX + 22},{y}" fill="none" stroke="{line}" stroke-width="4.5" stroke-linecap="round"/>')
            if s['gender'] == 'f':
                self.add(f'<path d="M{CX - 16},{y + 6} Q{CX},{y + 16} {CX + 16},{y + 6} Q{CX},{y + 10} {CX - 16},{y + 6} Z" fill="{lip}"/>')
        else:  # closed smile
            if s['gender'] == 'f':
                self.add(f'<path d="M{CX - 28},{y - 2} Q{CX},{y + 24} {CX + 28},{y - 2} Q{CX},{y + 8} {CX - 28},{y - 2} Z" fill="{lip}" stroke="{line}" stroke-width="3" stroke-linejoin="round"/>')
            else:
                self.add(f'<path d="M{CX - 28},{y - 2} Q{CX},{y + 20} {CX + 28},{y - 2}" fill="none" stroke="{line}" stroke-width="4.5" stroke-linecap="round"/>')
            for side in (-1, 1):
                self.add(f'<path d="M{CX + side * 28},{y - 2} q{side * 5},-3 {side * 6},-7" fill="none" stroke="{line}" stroke-width="3" stroke-linecap="round"/>')

    # ---------------------------------------------------------- facial hair
    def beard(self):
        s = self.s
        b = s.get('beard')
        if not b:
            return
        c = HAIR[s.get('beard_color') or s.get('hair_color', 'black')]
        o = ol(c, 0.35) if c not in (HAIR['white'], HAIR['grey']) else dk(c, 0.35)
        hw, hj = self.w / 2, self.j / 2
        cy = self.cy
        if b == 'stubble':
            self.add(f'<g clip-path="url(#face-{self.uid})"><path d="M{CX - hw},250 C{CX - hw + 10},300 {CX - 40},{cy + 10} {CX},{cy + 10} C{CX + 40},{cy + 10} {CX + hw - 10},300 {CX + hw},250 L{CX + hw},{cy + 20} L{CX - hw},{cy + 20} Z" fill="{c}" opacity="0.22"/></g>')
            return
        if b in ('full', 'short_full', 'long'):
            drop = {'full': 26, 'short_full': 12, 'long': 58}[b]
            outer = (f"M{CX - hw + 2},220 C{CX - hw},270 {CX - hj - 14},{cy - 20} {CX - 40},{cy + drop - 6} "
                     f"Q{CX},{cy + drop + 10} {CX + 40},{cy + drop - 6} C{CX + hj + 14},{cy - 20} {CX + hw},270 {CX + hw - 2},220 "
                     f"L{CX + hw - 16},222 C{CX + hw - 18},262 {CX + 56},280 {CX + 40},290 "
                     f"Q{CX},282 {CX - 40},290 C{CX - 56},280 {CX - hw + 18},262 {CX - hw + 16},222 Z")
            self.add(f'<path d="{outer}" fill="{c}" stroke="{o}" stroke-width="{LINE_W - 1}" stroke-linejoin="round"/>')
            # texture strands
            for x, y in ((-50, cy - 10), (-20, cy + 4), (16, cy + 6), (46, cy - 12), (0, cy + drop - 4)):
                self.add(f'<path d="M{CX + x},{y} q3,9 0,16" fill="none" stroke="{lt(c, 0.25)}" stroke-width="3" stroke-linecap="round" opacity="0.7"/>')
        elif b == 'goatee':
            self.add(f'<path d="M{CX - 30},{cy - 26} Q{CX},{cy - 34} {CX + 30},{cy - 26} Q{CX + 26},{cy + 14} {CX},{cy + 16} Q{CX - 26},{cy + 14} {CX - 30},{cy - 26} Z" fill="{c}" stroke="{o}" stroke-width="{LINE_W - 1}" stroke-linejoin="round"/>')
        elif b == 'chinstrap':
            self.add(f'<path d="M{CX - hw + 4},224 C{CX - hw + 2},280 {CX - hj - 8},{cy - 20} {CX},{cy + 6} C{CX + hj + 8},{cy - 20} {CX + hw - 2},280 {CX + hw - 4},224 L{CX + hw - 16},226 C{CX + hw - 18},280 {CX + hj - 6},{cy - 22} {CX},{cy - 10} C{CX - hj + 6},{cy - 22} {CX - hw + 18},280 {CX - hw + 16},226 Z" fill="{c}" stroke="{o}" stroke-width="3" stroke-linejoin="round"/>')

    def lower_lip(self):
        if self.s.get('beard') in ('full', 'long', 'short_full') and self.s.get('expr') not in ('grin', 'laugh'):
            self.add(f'<path d="M{CX - 16},312 Q{CX},322 {CX + 16},312" fill="none" stroke="{dk(self.skin, 0.1)}" stroke-width="6" stroke-linecap="round"/>')
            self.add(f'<path d="M{CX - 18},308 Q{CX},314 {CX + 18},308" fill="none" stroke="#3a2018" stroke-width="3.5" stroke-linecap="round"/>')

    def mustache(self):
        s = self.s
        m = s.get('mustache')
        if not m:
            return
        c = HAIR[s.get('beard_color') or s.get('hair_color', 'black')]
        o = dk(c, 0.35)
        if m == 'classic':
            d = f"M{CX},290 C{CX - 14},284 {CX - 34},286 {CX - 40},302 C{CX - 26},298 {CX - 12},300 {CX},296 C{CX + 12},300 {CX + 26},298 {CX + 40},302 C{CX + 34},286 {CX + 14},284 {CX},290 Z"
        elif m == 'thin':
            d = f"M{CX},292 C{CX - 14},288 {CX - 28},290 {CX - 32},298 C{CX - 20},296 {CX - 10},297 {CX},296 C{CX + 10},297 {CX + 20},296 {CX + 32},298 C{CX + 28},290 {CX + 14},288 {CX},292 Z"
        else:  # thick
            d = f"M{CX},286 C{CX - 18},280 {CX - 40},282 {CX - 46},306 C{CX - 30},300 {CX - 14},302 {CX},298 C{CX + 14},302 {CX + 30},300 {CX + 46},306 C{CX + 40},282 {CX + 18},280 {CX},286 Z"
        self.add(f'<path d="{d}" fill="{c}" stroke="{o}" stroke-width="3" stroke-linejoin="round"/>')

    # ---------------------------------------------------------------- hair
    def hair(self):
        s = self.s
        h = s.get('hair')
        if not h or h == 'bald':
            if h == 'bald':
                self.add(f'<ellipse cx="{CX - 34}" cy="{self.top + 22}" rx="26" ry="12" fill="#ffffff" opacity="0.28" transform="rotate(-18 {CX - 34} {self.top + 22})"/>')
            return
        c = HAIR[s.get('hair_color', 'black')]
        o = dk(c, 0.45) if c not in (HAIR['white'], HAIR['grey']) else dk(c, 0.4)
        hw = self.w / 2
        t = self.top
        L, R = CX - hw - 4, CX + hw + 4
        if h == 'short':
            d = (f"M{L},226 C{L - 6},150 {CX - 70},{t - 34} {CX},{t - 32} C{CX + 70},{t - 34} {R + 6},150 {R},226 "
                 f"L{R - 12},214 C{R - 14},176 {CX + 70},{t + 34} {CX + 20},{t + 38} "
                 f"C{CX - 20},{t + 46} {CX - 70},{t + 36} {L + 12},214 Z")
        elif h == 'side_part':
            d = (f"M{L},226 C{L - 10},140 {CX - 76},{t - 42} {CX - 6},{t - 38} C{CX + 80},{t - 40} {R + 10},140 {R},226 "
                 f"L{R - 12},206 C{R - 16},170 {CX + 90},{t + 30} {CX + 30},{t + 26} "
                 f"C{CX - 20},{t + 22} {CX - 50},{t + 10} {CX - 50},{t + 4} "
                 f"C{CX - 70},{t + 40} {L + 20},150 {L + 12},214 Z")
        elif h == 'fade':
            d = (f"M{L + 6},200 C{L + 2},140 {CX - 66},{t - 44} {CX},{t - 46} C{CX + 66},{t - 44} {R - 2},140 {R - 6},200 "
                 f"C{R - 18},170 {CX + 70},{t + 28} {CX},{t + 30} C{CX - 70},{t + 28} {L + 18},170 {L + 6},200 Z")
            # faded sides
            self.add(f'<path d="M{L + 4},228 L{L + 6},196 C{L + 20},176 {L + 30},170 {L + 40},172 L{L + 22},230 Z" fill="{c}" opacity="0.35"/>')
            self.add(f'<path d="M{R - 4},228 L{R - 6},196 C{R - 20},176 {R - 30},170 {R - 40},172 L{R - 22},230 Z" fill="{c}" opacity="0.35"/>')
        elif h == 'curly':
            pts = []
            import math
            n = 15
            for i in range(n + 1):
                a = math.pi + math.pi * i / n
                rx, ry = hw + 24, (226 - t) + 40
                pts.append((CX + rx * math.cos(a), 226 + ry * math.sin(a) * 0.9))
            d = f"M{L + 8},230 "
            for i in range(len(pts) - 1):
                x1, y1 = pts[i]
                x2, y2 = pts[i + 1]
                mx, my = (x1 + x2) / 2, (y1 + y2) / 2
                nx, ny = mx - CX, my - 226
                ln = (nx * nx + ny * ny) ** 0.5 or 1
                d += f"Q{mx + nx / ln * 22},{my + ny / ln * 22} {x2},{y2} "
            d += f"L{R - 8},230 L{R - 14},210 C{R - 20},170 {CX + 60},{t + 30} {CX},{t + 34} C{CX - 60},{t + 30} {L + 20},170 {L + 14},210 Z"
        elif h == 'buzz':
            d = (f"M{L + 4},214 C{L},150 {CX - 70},{t - 14} {CX},{t - 14} C{CX + 70},{t - 14} {R},150 {R - 4},214 "
                 f"C{R - 16},180 {CX + 70},{t + 24} {CX},{t + 26} C{CX - 70},{t + 24} {L + 16},180 {L + 4},214 Z")
            self.add(f'<path d="{d}" fill="{c}" opacity="0.85"/>')
            return
        elif h == 'receding':
            d = (f"M{L},232 C{L - 6},160 {CX - 76},{t - 22} {CX},{t - 22} C{CX + 76},{t - 22} {R + 6},160 {R},232 "
                 f"L{R - 12},214 C{R - 16},170 {CX + 50},{t + 2} {CX + 40},{t + 24} "
                 f"C{CX + 20},{t + 8} {CX - 20},{t + 8} {CX - 40},{t + 24} "
                 f"C{CX - 50},{t + 2} {L + 16},170 {L + 12},214 Z")
        elif h == 'wavy_top':
            d = (f"M{L},222 C{L - 12},130 {CX - 80},{t - 54} {CX},{t - 50} C{CX + 86},{t - 52} {R + 14},130 {R},222 "
                 f"L{R - 12},200 C{R - 10},160 {CX + 90},{t + 30} {CX + 50},{t + 20} "
                 f"C{CX + 30},{t + 40} {CX},{t + 10} {CX - 20},{t + 30} "
                 f"C{CX - 40},{t + 46} {CX - 70},{t + 20} {CX - 80},{t + 34} C{L + 20},160 {L + 14},190 {L + 12},214 Z")
        else:
            raise ValueError(h)
        self.add(f'<path d="{d}" fill="{c}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        self.add(f'<path d="M{CX - 60},{t - 8} C{CX - 30},{t - 28} {CX + 10},{t - 28} {CX + 34},{t - 18}" fill="none" stroke="{lt(c, 0.35)}" stroke-width="6" stroke-linecap="round" opacity="0.7"/>')

    # -------------------------------------------------------------- turban
    def turban(self):
        s = self.s
        tb = s.get('turban')
        if not tb:
            return
        c = s.get('turban_color', '#1f2a44')
        light = c.lower() in ('#f7f5ef', '#ffffff', '#efe6d2')
        o = '#9a958a' if light else ol(c, 0.45)
        layer = dk(c, 0.16) if not light else '#cfc8b8'
        hi = lt(c, 0.3)
        hw = self.w / 2
        t = self.top
        L, R = CX - hw - 16, CX + hw + 16
        by = 170  # lower edge of the wrap at the centre of the forehead (brows at ~196)
        if tb == 'litham':
            cy = self.cy
            # loose wrap passing under the chin, face fully visible
            self.add(f'<path d="M{L + 4},{by + 30} C{L - 10},300 {CX - 96},{cy + 34} {CX},{cy + 42} C{CX + 96},{cy + 34} {R + 10},300 {R - 4},{by + 30} '
                     f'L{R - 22},{by + 40} C{R - 12},296 {CX + 82},{cy + 8} {CX},{cy + 14} C{CX - 82},{cy + 8} {L + 12},296 {L + 22},{by + 40} Z" '
                     f'fill="{c}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX - 74},{cy + 24} Q{CX},{cy + 42} {CX + 74},{cy + 24}" fill="none" stroke="{layer}" stroke-width="4" stroke-linecap="round"/>')
        # main mass: wide and fairly low, wider than the skull
        d = (f"M{L},{by + 30} C{L - 22},{t - 6} {CX - 96},{t - 50} {CX},{t - 50} "
             f"C{CX + 96},{t - 50} {R + 22},{t - 6} {R},{by + 30} "
             f"C{CX + 70},{by + 6} {CX - 70},{by + 6} {L},{by + 30} Z")
        self.add(f'<path d="{d}" fill="{c}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        self.defs.append(f'<clipPath id="tb-{self.uid}"><path d="{d}"/></clipPath>')
        # wrapped bands: alternating diagonals, each with an outline so the folds read
        bands = [
            (f"M{L - 10},{by + 4} C{CX - 60},{t + 10} {CX + 40},{t - 6} {R + 10},{t - 20}", 26),
            (f"M{L - 10},{t + 8} C{CX - 40},{t - 30} {CX + 70},{t - 10} {R + 10},{by + 10}", 24),
            (f"M{L + 10},{t - 30} C{CX - 30},{t - 64} {CX + 60},{t - 54} {R},{t - 6}", 22),
        ]
        g = [f'<g clip-path="url(#tb-{self.uid})">']
        for k, (bp, wdt) in enumerate(bands):
            g.append(f'<path d="{bp}" fill="none" stroke="{o}" stroke-width="{wdt + 5}" stroke-linecap="round"/>')
            g.append(f'<path d="{bp}" fill="none" stroke="{c if k % 2 else lt(c, 0.05)}" stroke-width="{wdt}" stroke-linecap="round"/>')
            g.append(f'<path d="{bp}" fill="none" stroke="{hi}" stroke-width="3" stroke-linecap="round" opacity="0.6" transform="translate(0 -7)"/>')
        g.append('</g>')
        self.add(''.join(g))
        # re-stroke the silhouette over the bands
        self.add(f'<path d="{d}" fill="none" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        # tucked end of the cloth on one side
        if tb in ('tail', 'low', 'litham'):
            self.add(f'<path d="M{R - 8},{t + 20} C{R + 18},{t + 30} {R + 20},{t + 60} {R + 4},{t + 78} C{R - 4},{t + 60} {R - 14},{t + 44} {R - 8},{t + 20} Z" fill="{layer}" stroke="{o}" stroke-width="3.5" stroke-linejoin="round"/>')

    def turban_tail(self):
        s = self.s
        if s.get('turban') in ('tail', 'litham'):
            c = s.get('turban_color', '#1f2a44')
            o = ol(c, 0.45) if c.lower() not in ('#f7f5ef', '#ffffff') else '#9a958a'
            # cloth falling behind the right shoulder
            self.add(f'<path d="M{CX + 70},300 C{CX + 120},340 {CX + 150},390 {CX + 190},470 L{CX + 150},486 C{CX + 120},420 {CX + 90},370 {CX + 50},330 Z" fill="{dk(c, 0.08)}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')

    # --------------------------------------------------------------- hijab
    def hijab_back(self):
        s = self.s
        hj = s.get('hijab')
        if not hj:
            return
        c = s['hijab_color']
        o = ol(c, 0.42) if c.lower() not in ('#f7f5ef', '#ffffff', '#f4f1ea') else '#a39e93'
        hw = self.w / 2
        t = self.top
        if hj == 'melhfa':
            # large draped cloth: falls wide over both shoulders
            d = (f"M{CX},{t - 52} C{CX + 140},{t - 50} {CX + 150},230 {CX + 140},320 "
                 f"C{CX + 200},360 {CX + 236},420 {CX + 244},512 L{CX - 244},512 "
                 f"C{CX - 236},420 {CX - 200},360 {CX - 140},320 C{CX - 150},230 {CX - 140},{t - 50} {CX},{t - 52} Z")
        elif hj == 'turban_style':
            # modern wrap: compact around the head (neck covered by the top)
            d = (f"M{CX},{t - 44} C{CX + 124},{t - 44} {CX + 136},190 {CX + 124},240 "
                 f"C{CX + 116},270 {CX + 60},262 {CX},262 C{CX - 60},262 {CX - 116},270 {CX - 124},240 "
                 f"C{CX - 136},190 {CX - 124},{t - 44} {CX},{t - 44} Z")
        elif hj == 'short_wrap':
            # covers the head and the back of the neck; the drape over the
            # shoulders is drawn in hijab_front, on top of the outfit
            d = (f"M{CX},{t - 44} C{CX + 130},{t - 44} {CX + 140},226 {CX + 130},330 "
                 f"L{CX + 140},420 L{CX - 140},420 "
                 f"L{CX - 130},330 C{CX - 140},226 {CX - 130},{t - 44} {CX},{t - 44} Z")
        else:  # classic wrapped hijab, draping onto chest
            d = (f"M{CX},{t - 44} C{CX + 130},{t - 44} {CX + 140},226 {CX + 124},310 "
                 f"C{CX + 170},350 {CX + 210},400 {CX + 222},512 L{CX - 222},512 "
                 f"C{CX - 210},400 {CX - 170},350 {CX - 124},310 C{CX - 140},226 {CX - 130},{t - 44} {CX},{t - 44} Z")
        self.add(f'<path d="{d}" fill="{c}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        # pattern for the melhfa
        pat = s.get('pattern')
        if pat:
            pc = s.get('pattern_color', lt(c, 0.5))
            pid = f'pat-{self.uid}'
            if pat == 'dots':
                self.defs.append(f'<pattern id="{pid}" width="34" height="34" patternUnits="userSpaceOnUse"><circle cx="8" cy="8" r="4" fill="{pc}" opacity="0.8"/><circle cx="25" cy="25" r="2.6" fill="{pc}" opacity="0.6"/></pattern>')
            elif pat == 'tiedye':
                self.defs.append(f'<pattern id="{pid}" width="60" height="60" patternUnits="userSpaceOnUse"><circle cx="30" cy="30" r="16" fill="none" stroke="{pc}" stroke-width="5" opacity="0.55"/><circle cx="30" cy="30" r="5" fill="{pc}" opacity="0.6"/><circle cx="0" cy="0" r="9" fill="none" stroke="{pc}" stroke-width="4" opacity="0.45"/><circle cx="60" cy="60" r="9" fill="none" stroke="{pc}" stroke-width="4" opacity="0.45"/></pattern>')
            elif pat == 'stripes':
                # seamless diagonal stripes drawn inside the tile (no patternTransform:
                # flutter_svg / vector_graphics_compiler ignore it)
                self.defs.append(f'<pattern id="{pid}" width="30" height="30" patternUnits="userSpaceOnUse"><path d="M-8,8 L8,-8 M-8,38 L38,-8 M22,38 L38,22" stroke="{pc}" stroke-width="9" opacity="0.55"/></pattern>')
            elif pat == 'floral':
                self.defs.append(f'<pattern id="{pid}" width="56" height="56" patternUnits="userSpaceOnUse"><g fill="{pc}" opacity="0.65"><circle cx="28" cy="20" r="6"/><circle cx="20" cy="30" r="6"/><circle cx="36" cy="30" r="6"/><circle cx="28" cy="38" r="6"/></g><circle cx="28" cy="29" r="4" fill="{dk(c, 0.2)}" opacity="0.7"/></pattern>')
            self.add(f'<path d="{d}" fill="url(#{pid})" stroke="none"/>')
        if hj == 'melhfa':
            self.add(f'<path d="M{CX - 200},420 C{CX - 80},400 {CX + 60},440 {CX + 236},500" fill="none" stroke="{o}" stroke-width="{LINE_W}" stroke-linecap="round"/>')
            self.add(f'<path d="M{CX - 190},432 C{CX - 80},416 {CX + 50},454 {CX + 220},512" fill="none" stroke="{dk(c, 0.15)}" stroke-width="5" stroke-linecap="round"/>')
        # drape folds
        fc = dk(c, 0.13)
        for x in (-150, -110, 110, 150):
            if hj in ('turban_style', 'short_wrap'):
                break
            self.add(f'<path d="M{CX + x},{372 if abs(x) > 120 else 400} Q{CX + x * 1.1},450 {CX + x * 1.05},512" fill="none" stroke="{fc}" stroke-width="4" stroke-linecap="round"/>')

    def hijab_front(self):
        s = self.s
        hj = s.get('hijab')
        if not hj:
            return
        c = s['hijab_color']
        o = ol(c, 0.42) if c.lower() not in ('#f7f5ef', '#ffffff', '#f4f1ea') else '#a39e93'
        hw = self.w / 2
        t = self.top
        cy = self.cy
        if hj == 'melhfa' and s.get('hairline'):
            hc = HAIR[s.get('hair_color', 'black')]
            self.add(f'<path d="M{CX - hw + 8},200 C{CX - hw + 10},{t + 14} {CX - 40},{t + 6} {CX},{t + 8} C{CX + 40},{t + 6} {CX + hw - 10},{t + 14} {CX + hw - 8},200 C{CX + hw - 30},{t + 40} {CX + 40},{t + 36} {CX},{t + 44} C{CX - 40},{t + 36} {CX - hw + 30},{t + 40} {CX - hw + 8},200 Z" fill="{hc}" stroke="{dk(hc, 0.4)}" stroke-width="3" stroke-linejoin="round"/>')
        if hj == 'short_wrap':
            w2 = self.j / 2 + 22
            drape = (f"M{CX - hw - 30},300 C{CX - hw - 44},350 {CX - 176},396 {CX - 184},432 "
                     f"Q{CX - 90},470 {CX},462 Q{CX + 90},470 {CX + 184},432 "
                     f"C{CX + 176},396 {CX + hw + 44},350 {CX + hw + 30},300 "
                     f"L{CX + hw - 2},292 C{CX + w2},{cy + 10} {CX + 50},{cy + 26} {CX},{cy + 26} "
                     f"C{CX - 50},{cy + 26} {CX - w2},{cy + 10} {CX - hw + 2},292 Z")
            self.add(f'<path d="{drape}" fill="{c}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            self.add(f'<path d="M{CX - 120},420 Q{CX - 40},446 {CX + 30},440 M{CX + 60},446 Q{CX + 120},436 {CX + 160},424" fill="none" stroke="{dk(c, 0.13)}" stroke-width="4" stroke-linecap="round"/>')
        # frame around the face: outer band + under-chin wrap
        rim = 16 if hj != 'melhfa' else 12
        brow_y = t + (22 if hj == 'melhfa' else 34)
        if hj == 'turban_style':
            # ends at the ears and tucks under — no long sides
            d = (f"M{CX - hw + 4},272 C{CX - hw - 30},262 {CX - hw - 34},200 {CX - hw - 22},170 "
                 f"C{CX - 100},{t - 46} {CX + 100},{t - 46} {CX + hw + 22},170 "
                 f"C{CX + hw + 34},200 {CX + hw + 30},262 {CX + hw - 4},272 "
                 f"C{CX + hw + 4},220 {CX + 90},{brow_y} {CX},{brow_y} "
                 f"C{CX - 90},{brow_y} {CX - hw - 4},220 {CX - hw + 4},272 Z")
        else:
            d = (f"M{CX - hw - 30},300 C{CX - hw - 40},200 {CX - 110},{t - 46} {CX},{t - 46} "
                 f"C{CX + 110},{t - 46} {CX + hw + 40},200 {CX + hw + 30},300 "
                 f"L{CX + hw - 2},300 C{CX + hw + 4},220 {CX + 90},{brow_y} {CX},{brow_y} "
                 f"C{CX - 90},{brow_y} {CX - hw - 4},220 {CX - hw + 2},300 Z")
        self.add(f'<path d="{d}" fill="{c}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
        if s.get('pattern'):
            self.add(f'<path d="{d}" fill="url(#pat-{self.uid})"/>')
        # soft fold over the crown
        self.add(f'<path d="M{CX - 90},{t - 18} C{CX - 40},{t - 40} {CX + 40},{t - 40} {CX + 90},{t - 18}" fill="none" stroke="{dk(c, 0.12)}" stroke-width="4" stroke-linecap="round"/>')
        if hj != 'turban_style':
            # wrap under the chin
            w2 = self.j / 2 + 22
            self.add(f'<path d="M{CX - hw + 2},292 C{CX - w2},{cy + 10} {CX - 50},{cy + 26} {CX},{cy + 26} C{CX + 50},{cy + 26} {CX + w2},{cy + 10} {CX + hw - 2},292 '
                     f'L{CX + hw + 30},300 C{CX + hw + 30},{cy + 40} {CX + 80},{cy + 66} {CX},{cy + 70} C{CX - 80},{cy + 66} {CX - hw - 30},{cy + 40} {CX - hw - 30},300 Z" fill="{c}" stroke="{o}" stroke-width="{LINE_W}" stroke-linejoin="round"/>')
            if s.get('pattern'):
                self.add(f'<path d="M{CX - hw + 2},292 C{CX - w2},{cy + 10} {CX - 50},{cy + 26} {CX},{cy + 26} C{CX + 50},{cy + 26} {CX + w2},{cy + 10} {CX + hw - 2},292 L{CX + hw + 30},300 C{CX + hw + 30},{cy + 40} {CX + 80},{cy + 66} {CX},{cy + 70} C{CX - 80},{cy + 66} {CX - hw - 30},{cy + 40} {CX - hw - 30},300 Z" fill="url(#pat-{self.uid})"/>')
            self.add(f'<path d="M{CX - 60},{cy + 46} Q{CX},{cy + 60} {CX + 60},{cy + 46}" fill="none" stroke="{dk(c, 0.13)}" stroke-width="4" stroke-linecap="round"/>')
        else:
            # knot / volume at the back of the wrap
            self.add(f'<ellipse cx="{CX + 4}" cy="{t - 40}" rx="52" ry="24" fill="{dk(c, 0.06)}" stroke="{o}" stroke-width="{LINE_W}"/>')
            self.add(f'<path d="M{CX - 28},{t - 44} Q{CX + 4},{t - 60} {CX + 36},{t - 42}" fill="none" stroke="{dk(c, 0.15)}" stroke-width="4" stroke-linecap="round"/>')
        if s.get('pin'):
            self.add(f'<circle cx="{CX + hw + 10}" cy="288" r="7" fill="{s["pin"]}" stroke="{dk(s["pin"], 0.4)}" stroke-width="2"/>')
        if s.get('forehead_jewel'):
            jc = s['forehead_jewel']
            self.add(f'<path d="M{CX},{brow_y - 4} l-9,10 l9,12 l9,-12 z" fill="{jc}" stroke="{dk(jc, 0.4)}" stroke-width="2" stroke-linejoin="round"/>')

    # ------------------------------------------------------------- glasses
    def glasses(self):
        g = self.s.get('glasses')
        if not g:
            return
        c = self.s.get('glasses_color', '#2b2622')
        ey = 230
        for side in (-1, 1):
            x = CX + side * 42
            if g == 'round':
                self.add(f'<circle cx="{x}" cy="{ey}" r="27" fill="#ffffff" fill-opacity="0.14" stroke="{c}" stroke-width="5"/>')
            else:
                self.add(f'<rect x="{x - 30}" y="{ey - 21}" width="60" height="42" rx="10" fill="#ffffff" fill-opacity="0.14" stroke="{c}" stroke-width="5"/>')
            self.add(f'<path d="M{x + side * 28},{ey - 6} L{CX + side * (self.w / 2 - 6)},{ey - 12}" stroke="{c}" stroke-width="4.5" stroke-linecap="round"/>')
        self.add(f'<path d="M{CX - 16},{ey - 4} Q{CX},{ey - 14} {CX + 16},{ey - 4}" fill="none" stroke="{c}" stroke-width="4.5" stroke-linecap="round"/>')

    # -------------------------------------------------------------- render
    def render(self):
        s = self.s
        self.hijab_back()
        self.turban_tail()
        self.body()
        if not s.get('hijab') or s.get('hijab') == 'melhfa':
            self.ears()
        else:
            # ears hidden under the hijab
            pass
        self.head()
        self.cheeks()
        self.brows()
        self.eyes()
        self.nose()
        self.beard()
        self.mouth()
        self.lower_lip()
        self.mustache()
        self.glasses()
        self.hair()
        self.turban()
        self.hijab_front()
        defs = f"<defs>{''.join(self.defs)}</defs>" if self.defs else ''
        return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {W}" width="{W}" height="{W}">'
                f'{defs}<g transform="translate(256 262) scale(0.94) translate(-256 -262)">{"".join(self.out)}</g></svg>')


def render(spec):
    return A(spec).render()


if __name__ == '__main__':
    cat = json.load(open(sys.argv[1]))
    out = sys.argv[2]
    os.makedirs(out, exist_ok=True)
    for spec in cat:
        open(os.path.join(out, spec['id'] + '.svg'), 'w').write(render(spec))
    # contact sheet for review
    cols = 4
    rows = (len(cat) + cols - 1) // cols
    cell = 256
    parts = []
    for i, spec in enumerate(cat):
        x, y = (i % cols) * cell, (i // cols) * cell
        inner = render(spec)
        inner = inner.replace('<svg ', f'<svg x="{x}" y="{y}" width="{cell}" height="{cell}" ', 1).replace(f' width="{W}" height="{W}"', '', 1)
        bg = '#eef1f5' if (i // cols + i % cols) % 2 == 0 else '#e6eaf0'
        parts.append(f'<rect x="{x}" y="{y}" width="{cell}" height="{cell}" fill="{bg}"/>{inner}')
    open(os.path.join(out, '_sheet.svg'), 'w').write(
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{cols * cell}" height="{rows * cell}" viewBox="0 0 {cols * cell} {rows * cell}">{"".join(parts)}</svg>')
