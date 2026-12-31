"""Bake the four launch ribbons and their initial pose for the system window.

Run with Python and Pillow from any directory.
"""

from math import hypot
from pathlib import Path

from PIL import Image


MEDIA = Path(__file__).resolve().parents[1] / 'entry/src/main/resources/base/media'
RADIUS = 33.25
RIBBON_SCALE = 2
WINDOW_EDGE = 1280
WINDOW_MARK_EDGE = 555
# Geometry follows docs/icon-design/app_icon_gel_source.svg on a 512-unit canvas.
# The crop bounds match StartupSplash.ets.
RIBBONS = (
    ('violet', (114, 176), (176, 114), (70, 70, 220, 220), (139, 94, 242)),
    ('orange', (116.5, 321.5), (321.5, 116.5), (72, 72, 366, 366), (248, 119, 36)),
    ('gold', (220, 366), (366, 220), (176, 176, 410, 410), (244, 193, 31)),
    ('lilac', (336, 398), (398, 336), (292, 292, 442, 442), (188, 171, 246)),
)


def render_ribbon(start, end, bounds, color, scale):
    left, top, right, bottom = bounds
    width = round(right * scale) - round(left * scale)
    height = round(bottom * scale) - round(top * scale)
    origin_x, origin_y = round(left * scale), round(top * scale)
    dx, dy = end[0] - start[0], end[1] - start[1]
    length_squared = dx * dx + dy * dy
    center = (start[0] + start[1] + end[0] + end[1]) / 2
    face = Image.new('RGBA', (width, height))
    pixels = []
    for y in range(height):
        py = (origin_y + y + 0.5) / scale
        for x in range(width):
            px = (origin_x + x + 0.5) / scale
            sx, sy = px - start[0], py - start[1]
            along = max(0, min(1, (sx * dx + sy * dy) / length_squared))
            distance = hypot(sx - along * dx, sy - along * dy)
            # The signed distance gives a one-pixel antialiasing edge at the output scale.
            coverage = max(0, min(1, 0.5 + (RADIUS - distance) * scale))
            if not coverage:
                pixels.append((0, 0, 0, 0))
                continue
            side = max(-1, min(1, (px + py - center) / (RADIUS * 2 ** 0.5)))
            light = 0.13 * (max(0, -side) ** 1.25)
            shade = 0.085 * (max(0, side) ** 1.7)
            rgb = tuple(round(c * (1 - light - shade) + 255 * light) for c in color)
            pixels.append(rgb + (round(coverage * 255),))
    face.putdata(pixels)
    return face


def render_pose(edge, mark_edge):
    pose = Image.new('RGBA', (edge, edge))
    scale = mark_edge / 512
    offset = (edge - mark_edge) // 2
    for _, start, end, bounds, color in RIBBONS:
        layer = render_ribbon(start, end, bounds, color, scale)
        pose.alpha_composite(layer, (offset + round(bounds[0] * scale), offset + round(bounds[1] * scale)))
    return pose


def main():
    for name, start, end, bounds, color in RIBBONS:
        layer = render_ribbon(start, end, bounds, color, RIBBON_SCALE)
        layer.save(MEDIA / f'splash_ribbon_{name}.png', optimize=True)
    render_pose(256, 256).save(MEDIA / 'splash_window_ribbons.png', optimize=True)
    # Contain fits the canvas to the shorter window edge. Render the mark at
    # its final pixel size so that transparent padding does not cost sharpness.
    render_pose(WINDOW_EDGE, WINDOW_MARK_EDGE).save(MEDIA / 'splash_window_pose.png', optimize=True)


if __name__ == '__main__':
    main()
