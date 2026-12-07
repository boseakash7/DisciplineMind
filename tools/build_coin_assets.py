"""Builds the AI Token coin assets from the design mockup.

Lifts the coin artwork off its white background, drops the confetti that
surrounds it, trims to content and upscales for high-density screens.

Usage: python -P build/build_coin_assets.py <mockup path> <assets dir>
"""

import sys
from collections import deque

from PIL import Image

BG_LIMIT = 238  # channel value at or above which a pixel reads as background


def flood_background(px, w, h):
    """Background = white-ish pixels reachable from the border."""
    seen = [[False] * h for _ in range(w)]
    queue = deque()

    def consider(x, y):
        if 0 <= x < w and 0 <= y < h and not seen[x][y]:
            r, g, b = px[x, y][:3]
            if min(r, g, b) >= BG_LIMIT:
                seen[x][y] = True
                queue.append((x, y))

    for x in range(w):
        consider(x, 0)
        consider(x, h - 1)
    for y in range(h):
        consider(0, y)
        consider(w - 1, y)

    while queue:
        x, y = queue.popleft()
        consider(x + 1, y)
        consider(x - 1, y)
        consider(x, y + 1)
        consider(x, y - 1)

    return seen


def soften_shadow(px, w, h, background):
    """Clears the background and fades the grey drop shadow."""
    for x in range(w):
        for y in range(h):
            r, g, b, _ = px[x, y]
            if background[x][y]:
                px[x, y] = (255, 255, 255, 0)
                continue

            high, low = max(r, g, b), min(r, g, b)
            saturation = 0 if high == 0 else (high - low) / high
            luminance = high / 255

            if saturation < 0.12 and luminance > 0.86:
                alpha = int(255 * min(1.0, max(0.0, (1 - luminance) / 0.14)))
                px[x, y] = (r, g, b, alpha)


def keep_largest_shape(px, w, h):
    """Drops every opaque island except the biggest one (the confetti)."""
    seen = [[False] * h for _ in range(w)]
    best, shapes = None, []

    for sx in range(w):
        for sy in range(h):
            if seen[sx][sy] or px[sx, sy][3] < 24:
                continue
            shape, queue = [], deque([(sx, sy)])
            seen[sx][sy] = True
            while queue:
                x, y = queue.popleft()
                shape.append((x, y))
                for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                    if 0 <= nx < w and 0 <= ny < h and not seen[nx][ny]:
                        if px[nx, ny][3] >= 24:
                            seen[nx][ny] = True
                            queue.append((nx, ny))
            shapes.append(shape)
            if best is None or len(shape) > len(best):
                best = shape

    for shape in shapes:
        if shape is best:
            continue
        for x, y in shape:
            px[x, y] = (255, 255, 255, 0)

    return len(shapes), len(best or [])


def build(src, box, out_path, scale):
    image = src.crop(box).convert("RGBA")
    w, h = image.size
    px = image.load()

    background = flood_background(px, w, h)
    soften_shadow(px, w, h, background)
    islands, kept = keep_largest_shape(px, w, h)

    image = image.crop(image.getbbox())
    image = image.resize(
        (image.width * scale, image.height * scale), Image.LANCZOS
    )
    image.save(out_path)
    print(
        f"{out_path}: {image.size} from {box} "
        f"({islands} islands, kept {kept}px)"
    )


def main():
    mockup, assets = sys.argv[1], sys.argv[2]
    src = Image.open(mockup)

    # Hero coin stack from the "Tokens Added Successfully!" screen.
    build(src, (424, 712, 580, 842), f"{assets}/ai_token_stack.png", 3)
    # Inline coin used in fee rows, balance tiles and pack cards.
    build(src, (32, 807, 76, 851), f"{assets}/ai_token_coin.png", 4)


if __name__ == "__main__":
    main()
