#!/usr/bin/env python3
"""Draws the frames, lines, splatters and the figure of SdWa5Theme from numbers.

Every drawing is our own, nothing is traced or copied. The seeds are fixed, so a run without a
change writes the same files again. Needs Python only. Writes into the theme, or into another folder:

    tools/shopware/theme-art/art.py [FOLDER]
"""

import math
import pathlib
import random
import sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
ASSETS = ROOT / "shopware-html-data/custom/static-plugins/SdWa5Theme/src/Resources/app/storefront/src/assets"

INK = "#0a0a0f"
CHALK = "#cfc8ba"
CHALK_DIM = "#8a8273"
GREEN = "#1fe51f"


def num(value):
    """Shortest text of a coordinate with one decimal."""
    text = f"{value:.1f}"
    if text.endswith(".0"):
        text = text[:-2]
    return "0" if text == "-0" else text


def path(points, close=True):
    """Steps from point to point in tenths, which is far shorter than full coordinates."""
    tenths = [(round(x * 10), round(y * 10)) for x, y in points]
    text = f"M{num(tenths[0][0] / 10)} {num(tenths[0][1] / 10)}l"
    first = True
    for (ax, ay), (bx, by) in zip(tenths, tenths[1:]):
        if (ax, ay) == (bx, by):
            continue
        for value in (bx - ax, by - ay):
            part = num(value / 10).replace("0.", ".", 1) if abs(value) < 10 else num(value / 10)
            text += part if first or part.startswith("-") else f" {part}"
            first = False
    return text + ("Z" if close else "")


def svg(width, height, content, extra=""):
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{width}" height="{height}" '
        f'viewBox="0 0 {width} {height}"{extra}>{content}</svg>\n'
    )


def wave(rng, period, strength, octaves=(1, 2, 3, 5)):
    """A wobble that repeats after `period`, so tiles join without a step."""
    parts = [(k, rng.uniform(0.4, 1) / math.sqrt(k), rng.uniform(0, math.tau)) for k in octaves]
    total = sum(weight for _, weight, _ in parts)

    def value(position):
        angle = math.tau * position / period
        return strength * sum(w * math.sin(k * angle + p) for k, w, p in parts) / total

    return value


# ---------------------------------------------------------------- Frame

SIZE = 320
CORNER = 40
TILE = SIZE - 2 * CORNER
LEFT = 8
RIGHT = SIZE - 16


def frame(seed, line_colour, hatch_colour):
    """Nine-slice frame: an uneven ink line and a hatched shadow at the right and at the bottom."""
    rng = random.Random(seed)
    lines = []

    for side in ("top", "right", "bottom", "left"):
        outer = wave(rng, TILE, 0.8)
        inner = wave(rng, TILE, 1.2)
        start = LEFT - rng.uniform(2, 6)
        end = RIGHT + rng.uniform(1, 5)
        steps = 26
        outside, inside = [], []

        for index in range(steps + 1):
            t = start + (end - start) * index / steps
            taper = min(1, index / 1.5, (steps - index) / 1.5) * 0.85 + 0.15
            outside.append((t, -(0.7 + outer(t)) * taper))
            inside.append((t, (2.5 + inner(t)) * taper))

        band = outside + inside[::-1]
        if side == "top":
            lines.append(path([(t, LEFT + d) for t, d in band]))
        elif side == "bottom":
            lines.append(path([(t, RIGHT - d) for t, d in band]))
        elif side == "left":
            lines.append(path([(LEFT + d, t) for t, d in band]))
        else:
            lines.append(path([(RIGHT - d, t) for t, d in band]))

    count = 40
    pitch = TILE / count
    jitter = [(rng.uniform(-1.3, 1.3), rng.uniform(7, 12), rng.uniform(1.2, 2.1)) for _ in range(count)]
    hatch = []

    for index in range(-6, count + 8):
        shift, length, width = jitter[index % count]
        t = CORNER + index * pitch + shift
        if LEFT + 14 < t < RIGHT + 4:
            hatch.append(path([(RIGHT, t), (RIGHT + length, t - length), (RIGHT, t + width)]))
            hatch.append(path([(t, RIGHT), (t - length, RIGHT + length), (t + width, RIGHT)]))

    content = f'<path fill="{hatch_colour}" d="{"".join(hatch)}"/><path fill="{line_colour}" d="{"".join(lines)}"/>'
    return svg(SIZE, SIZE, content)


# ---------------------------------------------------------- Strokes, as masks

def rule(seed):
    """Endless uneven line for the header and the footer."""
    rng = random.Random(seed)
    width = 960
    top, bottom = wave(rng, width, 1.1, (2, 3, 7, 11)), wave(rng, width, 1.3, (1, 4, 6, 13))
    xs = range(0, width + 1, 12)
    band = [(x, 2.2 + top(x)) for x in xs] + [(x, 5 + bottom(x)) for x in reversed(xs)]
    return svg(width, 8, f'<path d="{path(band)}"/>')


def brush(seed):
    """One dry brush stroke below a headline."""
    rng = random.Random(seed)
    width, height = 420, 26
    parts = []

    for bristle in range(9):
        middle = 6 + bristle * 1.7
        wobble = wave(rng, 700, 1.6)
        start = rng.uniform(0, 14)
        end = width - rng.uniform(0, 60) - abs(bristle - 3) * 5
        thick = rng.uniform(1.3, 2.6)
        steps = 22
        upper, lower = [], []
        for index in range(steps + 1):
            x = start + (end - start) * index / steps
            y = middle + wobble(x) - 4 * math.sin(math.pi * x / width) + 3
            half = thick * (1 - 0.65 * index / steps) * min(1, index / 1.2 + 0.25)
            upper.append((x, y - half))
            lower.append((x, y + half))
        parts.append(path(upper + lower[::-1]))

    return svg(width, height, f'<path d="{"".join(parts)}"/>', ' preserveAspectRatio="none"')


def torn(seed, depth, flip=False):
    """Torn paper: solid at the bottom, a ragged edge at the top. Flipped, it is the upper end of the picture."""
    rng = random.Random(seed)
    width, height = 1200, 44
    slow, fast = wave(rng, width, 7, (1, 2, 3, 5, 8)), wave(rng, width, 3, (13, 21, 34))
    points = []
    x = 0
    while x < width:
        points.append((x, depth + slow(x) + fast(x) + rng.uniform(-1.8, 1.8)))
        x += rng.uniform(5, 13)
    points.append((width, points[0][1]))
    # The last rows stay clear, because a scaled tile bleeds its lower edge into the upper one.
    band = [(0, height - 2)] + points + [(width, height - 2)]
    if flip:
        band = [(x, height - y) for x, y in band]
    return svg(width, height, f'<path d="{path(band)}"/>')


# --------------------------------------------------------------- Splatter

def smooth(points):
    """Closed curve through the middles of the sides."""
    count = len(points)
    middles = [
        ((points[i][0] + points[(i + 1) % count][0]) / 2, (points[i][1] + points[(i + 1) % count][1]) / 2)
        for i in range(count)
    ]
    text = f"M{num(middles[-1][0])} {num(middles[-1][1])}"
    for (cx, cy), (x, y) in zip(points, middles):
        text += f"Q{num(cx)} {num(cy)} {num(x)} {num(y)}"
    return text + "Z"


def blob(cx, cy, along, across, angle, points=8):
    ring = []
    for step in range(points):
        turn = math.tau * step / points
        u, v = along * math.cos(turn), across * math.sin(turn)
        ring.append((cx + u * math.cos(angle) - v * math.sin(angle), cy + u * math.sin(angle) + v * math.cos(angle)))
    return smooth(ring)


def splat_path(rng, cx, cy, radius, arms):
    """A thrown blot: an uneven body, thin arms with a drop at the end, and spray. All parts turn the same way."""
    bump = wave(rng, math.tau, radius * 0.42, (2, 3, 5, 7, 9, 11))
    parts = [smooth([
        (cx + (radius + bump(a)) * math.cos(a) * 1.08, cy + (radius + bump(a)) * math.sin(a) * 0.92)
        for a in (math.tau * i / 44 for i in range(44))
    ])]

    for _ in range(arms):
        angle = rng.uniform(0, math.tau)
        reach = radius * rng.choice((1.25, 1.4, 1.5, 1.7, 2.1))
        root_half = rng.uniform(0.09, 0.24)
        tip = radius * rng.uniform(0.025, 0.075)
        bend = rng.uniform(-0.05, 0.05)

        def at(distance, turn):
            return cx + distance * math.cos(angle + turn), cy + distance * math.sin(angle + turn)

        parts.append(smooth([
            at(radius * 0.7, -root_half), at(radius * 1.02, -root_half * 0.42), at(reach * 0.86, bend - tip / reach * 0.5),
            at(reach, bend), at(reach * 0.86, bend + tip / reach * 0.5), at(radius * 1.02, root_half * 0.42),
            at(radius * 0.7, root_half),
        ]))
        x, y = at(reach, bend)
        parts.append(blob(x, y, tip * rng.uniform(1.2, 2.2), tip, angle))

        for _ in range(rng.randint(0, 3)):
            distance = reach + radius * rng.uniform(0.12, 0.6)
            x, y = at(distance, bend + rng.uniform(-0.09, 0.09))
            size = tip * rng.uniform(0.35, 1.15)
            parts.append(blob(x, y, size * rng.uniform(1, 2.4), size, angle, 6))

    return "".join(parts)


def splat(seed, arms):
    """A splatter with a drawn highlight left open, used as a mask."""
    rng = random.Random(seed)
    shape = splat_path(rng, 200, 200, 76, arms)
    shine = ink([(146, 196), (152, 170), (172, 150), (197, 143)], 9) + ink([(143, 222), (142, 211)], 7)
    return svg(400, 400, (
        f'<mask id="m"><path fill="#fff" d="M0 0h400v400H0z"/><path d="{shine}"/></mask>'
        f'<path mask="url(#m)" d="{shape}"/>'
    ))


# ------------------------------------------------------------------- Ink pen

def curve(points, density=8):
    """Catmull-Rom curve through all points."""
    if len(points) == 2:
        return points
    padded = [points[0]] + list(points) + [points[-1]]
    result = []
    for i in range(1, len(padded) - 2):
        p0, p1, p2, p3 = padded[i - 1:i + 3]
        for step in range(density):
            t = step / density
            result.append(tuple(
                0.5 * (2 * p1[k] + (p2[k] - p0[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t * t
                       + (3 * p1[k] - p0[k] - 3 * p2[k] + p3[k]) * t ** 3)
                for k in (0, 1)
            ))
    result.append(points[-1])
    return result


def ink(points, width, density=8):
    """A pen stroke that is thick in the middle and thin at both ends."""
    line = curve(points, density)
    upper, lower = [], []
    for index, (x, y) in enumerate(line):
        ax, ay = line[max(0, index - 1)]
        bx, by = line[min(len(line) - 1, index + 1)]
        length = math.hypot(bx - ax, by - ay) or 1
        nx, ny = -(by - ay) / length, (bx - ax) / length
        progress = index / (len(line) - 1)
        half = width / 2 * (0.18 + 0.82 * math.sin(math.pi * progress) ** 0.7)
        upper.append((x + nx * half, y + ny * half))
        lower.append((x - nx * half, y - ny * half))
    return path(upper + lower[::-1])


# ------------------------------------------------------------------ Figure
#
# Our own figure: a hood, a respirator whose filters are speaker cones, a level meter instead of eyes, an XLR
# socket as the mouth and the cable that fell out of it. The five tally marks on the hood stand for the 5.

RIM = "#d9d3c6"
BLACK = "#0a0a0f"


def closed(points, density=4):
    """Closed smooth outline through all points."""
    count = len(points)
    looped = [points[(i - 1) % count] for i in range(count + 3)]
    result = []
    for i in range(1, count + 1):
        p0, p1, p2, p3 = looped[i - 1], looped[i], looped[i + 1], points[(i + 1) % count]
        for step in range(density):
            t = step / density
            result.append(tuple(
                0.5 * (2 * p1[k] + (p2[k] - p0[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t * t
                       + (3 * p1[k] - p0[k] - 3 * p2[k] + p3[k]) * t ** 3)
                for k in (0, 1)
            ))
    return result


def outline(rng, points, width):
    """Ink around a shape, thicker at the lower right, as if the light came from the upper left."""
    line = closed(points)
    cx = sum(x for x, _ in line) / len(line)
    cy = sum(y for _, y in line) / len(line)
    wobble = wave(rng, len(line), width * 0.22)
    outer, inner = [], []
    for index, (x, y) in enumerate(line):
        length = math.hypot(x - cx, y - cy) or 1
        nx, ny = (x - cx) / length, (y - cy) / length
        weight = width * (0.75 + 0.45 * (nx + ny) / 1.41) + wobble(index)
        outer.append((x + nx * weight * 0.5, y + ny * weight * 0.5))
        inner.append((x - nx * weight * 0.5, y - ny * weight * 0.5))
    return path(outer) + path(inner[::-1])


def hatch_along(rng, line, angle, shortest, longest, spacing, width):
    """Shading strokes that start on a line and run out to a point."""
    strokes = []
    dense = curve(line, 40)
    travelled = 0
    for (ax, ay), (bx, by) in zip(dense, dense[1:]):
        travelled += math.hypot(bx - ax, by - ay)
        if travelled < spacing:
            continue
        travelled = 0
        length = rng.uniform(shortest, longest)
        turn = angle + rng.uniform(-0.06, 0.06)
        half = width * rng.uniform(0.7, 1.2) / 2
        nx, ny = -math.sin(turn) * half, math.cos(turn) * half
        strokes.append(path([
            (bx + nx, by + ny), (bx + length * math.cos(turn), by + length * math.sin(turn)), (bx - nx, by - ny),
        ]))
    return "".join(strokes)


def ring(cx, cy, rx, ry, count=14):
    return [(cx + rx * math.cos(math.tau * i / count), cy + ry * math.sin(math.tau * i / count)) for i in range(count)]


def speaker(rng, cx, cy, side):
    """One filter of the respirator, a loudspeaker seen slightly from the side."""
    parts = []

    def shape(points, colour):
        parts.append(f'<path fill="{colour}" d="{path(closed(points))}"/>')

    def line(d, colour=BLACK):
        parts.append(f'<path fill="{colour}" d="{d}"/>')

    shape(ring(cx - side * 9, cy + 4, 70, 78), "#23232f")
    line(outline(rng, ring(cx - side * 9, cy + 4, 70, 78), 8))
    shape(ring(cx, cy, 68, 76), "#6d6d80")
    line(outline(rng, ring(cx, cy, 68, 76), 6))

    for index in range(8):
        angle = math.tau * (index + 0.5) / 8
        x, y = cx + 60 * math.cos(angle), cy + 67.5 * math.sin(angle)
        shape(ring(x, y, 4.2, 4.6, 6), BLACK)
        line(path([(x - 2, y - 1.6), (x + 2.4, y + 0.6), (x + 1.9, y + 1.8), (x - 2.4, y - 0.4)]), RIM)

    shape(ring(cx, cy, 52, 59), BLACK)
    parts.append(
        f'<ellipse cx="{num(cx)}" cy="{num(cy)}" rx="46.5" ry="53" fill="none" stroke="#3b3b4a" stroke-width="3.5"/>'
    )
    shape(ring(cx, cy, 41, 47), "#c79a55")
    shade = [(cx + 41 * math.cos(a), cy + 47 * math.sin(a)) for a in (math.radians(d) for d in range(-50, 131, 15))]
    inside = [(cx + 30 * math.cos(a) - 3, cy + 34 * math.sin(a) - 4)
              for a in (math.radians(d) for d in range(130, -51, -15))]
    line(path(shade + inside), "#8b6230")

    ribs = []
    for index in range(22):
        angle = math.tau * index / 22 + rng.uniform(-0.05, 0.05)
        reach = rng.uniform(0.62, 0.8)
        ribs.append(ink([
            (cx + 41 * math.cos(angle), cy + 47 * math.sin(angle)),
            (cx + 41 * reach * math.cos(angle), cy + 47 * reach * math.sin(angle)),
        ], 2.6 if math.cos(angle) + math.sin(angle) > 0 else 1.5))
    line("".join(ribs))
    line(outline(rng, ring(cx, cy, 41, 47), 4))

    shape(ring(cx + side * 2, cy, 17, 19), "#2c2c3a")
    line(outline(rng, ring(cx + side * 2, cy, 17, 19), 4))
    line(ink([(cx - 8 + side * 2, cy - 1), (cx - 5 + side * 2, cy - 9), (cx + 3 + side * 2, cy - 12)], 3.6), RIM)
    line(ink([(cx - 58, cy - 26), (cx - 47, cy - 50), (cx - 26, cy - 66)], 4), "#b9b9c8")
    return "".join(parts)


def figure():
    rng = random.Random(55)
    parts = []

    def shape(points, colour, smooth_edges=True):
        parts.append(f'<path fill="{colour}" d="{path(closed(points) if smooth_edges else points)}"/>')

    def line(d, colour=BLACK):
        parts.append(f'<path fill="{colour}" d="{d}"/>')

    # Paint behind the figure.
    line(splat_path(random.Random(12), 335, 290, 195, 22), GREEN)

    body = [(60, 640), (74, 560), (118, 498), (190, 462), (265, 440), (340, 432), (415, 440), (490, 462), (562, 498),
            (606, 560), (620, 640), (340, 668)]
    hood = [(336, 34), (398, 52), (470, 104), (520, 186), (540, 290), (528, 390), (478, 468), (410, 506), (340, 516),
            (270, 506), (202, 468), (152, 390), (140, 290), (160, 186), (208, 104), (276, 54)]
    opening = [(338, 128), (408, 142), (458, 196), (480, 290), (468, 380), (420, 446), (340, 470), (260, 446),
               (212, 380), (200, 290), (222, 196), (270, 142)]

    # The cable lies behind the shoulder and comes up beside the head.
    cable = curve([(560, 640), (640, 588), (662, 500), (612, 430), (622, 350), (604, 292)], 14)
    cable_text = path(cable, close=False)
    silhouette = path(closed(body)) + path(closed(hood))
    parts.append(
        f'<g fill="none" stroke-linejoin="round" stroke-linecap="round" stroke="{RIM}">'
        f'<path stroke-width="22" d="{silhouette}"/><path stroke-width="28" d="{cable_text}"/></g>'
        f'<g fill="none" stroke-linecap="round"><path stroke="{BLACK}" stroke-width="17" d="{cable_text}"/>'
        f'<path stroke="#e5231f" stroke-width="9" d="{cable_text}"/>'
        f'<path stroke="#ff7a70" stroke-width="2" stroke-dasharray="26 15 9 22" transform="translate(-2 -1)" d="{cable_text}"/></g>'
    )

    # Shoulders.
    shape(body, "#2a2a39")
    shape([(74, 600), (90, 548), (132, 506), (200, 474), (262, 460), (214, 498), (160, 530), (124, 580), (110, 640),
           (72, 640)], "#41415a")
    line(hatch_along(rng, [(606, 640), (598, 566), (556, 506), (490, 472)], math.radians(196), 30, 88, 8, 5))
    line(ink([(152, 640), (160, 596), (186, 556)], 6) + ink([(520, 640), (514, 600), (494, 566)], 6))
    line(outline(rng, body, 10))

    # Hood with its light side, its folds and the shading of the far side.
    shape(hood, "#34344a")
    shape([(330, 40), (276, 60), (212, 110), (166, 190), (147, 290), (158, 384), (196, 448), (192, 380), (186, 290),
           (208, 196), (262, 124), (330, 92)], "#50506c")
    line(hatch_along(rng, [(420, 62), (478, 112), (526, 190), (542, 290), (530, 390), (480, 468), (412, 506)],
                     math.radians(200), 18, 56, 7, 5))
    folds = [
        [(212, 112), (232, 140), (238, 168)], [(164, 196), (190, 214), (206, 240)], [(146, 320), (172, 326), (196, 322)],
        [(176, 424), (204, 412), (222, 396)], [(280, 56), (290, 84), (288, 112)], [(256, 500), (278, 478), (290, 462)],
        [(424, 500), (408, 480), (398, 464)],
    ]
    line("".join(ink(fold, 6) for fold in folds))
    line(outline(rng, hood, 10))
    shape(opening, "#08080c")
    line(outline(rng, opening, 9))
    line(ink([(216, 250), (228, 200), (264, 156), (318, 140)], 3.5), "#6d6d8c")

    # Five tally marks, sprayed on the hood.
    marks = [ink([(300 + 17 * i, 66 + (i % 2) * 2), (302 + 17 * i, 84), (299 + 17 * i, 106 - (i % 2) * 3)], 8, 5)
             for i in range(4)]
    line("".join(marks) + ink([(284, 102), (322, 88), (370, 66)], 8, 5), GREEN)

    # Respirator.
    mask = [(340, 268), (392, 282), (428, 330), (424, 402), (392, 456), (340, 478), (288, 456), (256, 402), (252, 330),
            (288, 282)]
    shape(mask, "#474759")
    shape([(336, 272), (292, 288), (262, 334), (264, 396), (292, 446), (300, 400), (296, 346), (312, 304)], "#6a6a80")
    line(hatch_along(rng, [(396, 286), (426, 332), (424, 402), (394, 454), (346, 476)], math.radians(205), 14, 40, 6, 4))
    line(ink([(312, 300), (340, 292), (368, 300)], 5) + ink([(318, 314), (340, 307), (362, 314)], 4))
    line(outline(rng, mask, 8))

    # Level meter instead of eyes, along a slight bow.
    def bow(x, y):
        return x, y + 9 * ((x - 340) / 110) ** 2

    def bar(left, top, right, bottom, steps=8):
        upper = [bow(left + (right - left) * i / steps, top) for i in range(steps + 1)]
        lower = [bow(right - (right - left) * i / steps, bottom) for i in range(steps + 1)]
        return upper + lower

    shell = bar(214, 190, 466, 276)
    line(path(shell), "#6d6d80")
    line(path(bar(222, 240, 458, 270)), "#4b4b5e")
    frame_line = []
    for start, end, width in (((214, 190), (466, 190), 7), ((466, 276), (214, 276), 9)):
        frame_line.append(ink([bow(start[0] + (end[0] - start[0]) * i / 6, start[1]) for i in range(7)], width))
    corner_l, corner_r = bow(214, 190), bow(466, 190)
    low_l, low_r = bow(214, 276), bow(466, 276)
    frame_line.append(ink([(corner_l[0], corner_l[1] - 5), (211, 238), (low_l[0], low_l[1] + 5)], 8))
    frame_line.append(ink([(corner_r[0], corner_r[1] - 5), (469, 238), (low_r[0], low_r[1] + 5)], 10))
    line("".join(frame_line))
    line(path(bar(228, 202, 452, 264)), BLACK)

    levels = [2, 4, 5, 4, 3, 2, 3, 1, 1, 2, 4, 3, 5, 4, 2, 1]
    lamps = {"#1fe51f": [], "#e8c21f": [], "#ff3b36": [], "#22222e": []}
    for column, level in enumerate(levels):
        left = 235 + column * 13.2
        for row in range(5):
            bottom = 259 - row * 11
            points = [bow(left, bottom - 7.5), bow(left + 9.6, bottom - 7.5), bow(left + 9.6, bottom), bow(left, bottom)]
            colour = "#22222e" if row >= level else ("#1fe51f", "#1fe51f", "#1fe51f", "#e8c21f", "#ff3b36")[row]
            lamps[colour].append(path(points))
    for colour, cells in lamps.items():
        line("".join(cells), colour)
    parts.append(f'<path fill="#fff" opacity=".16" d="{path([bow(246, 203), bow(286, 203), bow(262, 263), bow(229, 263)])}"/>')

    # Mouth: an XLR socket.
    shape(ring(340, 404, 39, 39), "#9a9aac")
    line(outline(rng, ring(340, 404, 39, 39), 6))
    shape(ring(340, 404, 28, 28), BLACK)
    line(path([(334, 372), (346, 372), (345, 383), (335, 383)]), BLACK)
    for x, y in ((328, 398), (352, 398), (340, 417)):
        shape(ring(x, y, 5.6, 5.6, 7), "#6d6d80")
        shape(ring(x + 0.8, y + 0.8, 3.2, 3.2, 6), "#000")
    line(ink([(309, 394), (316, 380), (330, 370)], 4), "#e4e4ee")

    # Filters.
    parts.append(speaker(rng, 222, 392, -1))
    parts.append(speaker(rng, 458, 392, 1))

    # Drawstrings that end in jack plugs.
    for points, x, y in (
        ([(286, 498), (276, 530), (282, 566)], 282, 566),
        ([(396, 498), (408, 536), (400, 580)], 400, 580),
    ):
        cord = path(curve(points), close=False)
        parts.append(
            f'<g fill="none" stroke-linecap="round"><path stroke="{BLACK}" stroke-width="13" d="{cord}"/>'
            f'<path stroke="{RIM}" stroke-width="6" d="{cord}"/></g>'
        )
        line(path([(x - 9, y - 2), (x + 9, y - 2), (x + 8, y + 24), (x + 5, y + 26), (x + 5, y + 44), (x, y + 53),
                   (x - 5, y + 44), (x - 5, y + 26), (x - 8, y + 24)]))
        line(path([(x - 5, y + 2), (x + 5, y + 2), (x + 4, y + 21), (x - 4, y + 21)]), "#e5231f")
        line(path([(x - 2, y + 27), (x + 2.4, y + 27), (x + 2.4, y + 42), (x, y + 47), (x - 2, y + 42)]), "#d6d6e2")

    # The plug that fell out, and the sparks.
    parts.append(f'<g transform="translate(604 296) rotate(-24)">'
                 f'<path fill="{RIM}" stroke="{RIM}" stroke-width="11" stroke-linejoin="round" d="M-17 4L-20-62L20-62L17 4Z"/>'
                 f'<path fill="{BLACK}" d="M-19 6L-23-65L23-65L19 6Z"/>'
                 f'<path fill="#9a9aac" d="M-13 1L-16-59L16-59L13 1Z"/><path fill="#d6d6e2" d="M-13 1L-16-59L-6-59L-5 1Z"/>'
                 f'<path fill="{BLACK}" d="M-15-40L15-40L15-36L-15-35ZM4-30H11V-14H4Z"/>'
                 f'<path fill="{BLACK}" d="M-13-86H-4V-63H-13ZM4-86H13V-63H4ZM-4.500-92H4.500V-63H-4.500Z"/>'
                 f'<path fill="{RIM}" d="M-10-83H-7V-66H-10ZM7-83H10V-66H7ZM-1.500-89H1.500V-66H-1.500Z"/></g>')
    sparks = [[(548, 186), (536, 164)], [(566, 172), (566, 142)], [(584, 178), (598, 154)], [(536, 206), (512, 200)]]
    line("".join(ink([a, ((a[0] + b[0]) / 2 + 2, (a[1] + b[1]) / 2), b], 13) for a, b in sparks))
    line("".join(ink([a, ((a[0] + b[0]) / 2 + 2, (a[1] + b[1]) / 2), b], 7) for a, b in sparks), "#e8c21f")

    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="860" height="760" viewBox="-90 -140 860 760">'
        + "".join(parts) + "</svg>\n"
    )


def write_all(target):
    masked_figure = figure()
    files = {
        "frame-a-light.svg": frame(5, INK, INK),
        "frame-a-dark.svg": frame(5, CHALK, CHALK_DIM),
        "frame-b-light.svg": frame(23, INK, INK),
        "frame-b-dark.svg": frame(23, CHALK, CHALK_DIM),
        "frame-hover.svg": frame(5, GREEN, GREEN),
        "rule.svg": rule(3),
        "brush.svg": brush(8),
        "torn.svg": torn(4, 20),
        "torn-paper.svg": torn(9, 13),
        "torn-top.svg": torn(14, 24, True),
        "torn-top-paper.svg": torn(19, 17, True),
        "splat-a.svg": splat(12, 19),
        "splat-b.svg": splat(44, 17),
    }
    files = {f"art/{name}": content for name, content in files.items()}

    # The core shows these two on its error and its maintenance page, and a theme file of the same name wins.
    files["illustration/404_error.svg"] = masked_figure
    files["illustration/maintenance_mode.svg"] = masked_figure

    for name, content in files.items():
        file = target / name
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content)
        print(f"{name:34} {len(content):6} bytes")


if __name__ == "__main__":
    write_all(pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ASSETS)
