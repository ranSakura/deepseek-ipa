#!/usr/bin/env python3
"""生成 iOS App 图标：先画一张 1024x1024 底图，再按 AppIcon 需要的尺寸缩放。

用法：python tools/make_icon.py
依赖：Pillow（pip install pillow）
"""

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
ICONSET = ROOT / "Sources" / "Assets.xcassets" / "AppIcon.appiconset"

CANVAS = 1024
TOP_COLOR = (77, 107, 254)     # #4D6BFE
BOTTOM_COLOR = (43, 63, 214)  # #2B3FD6
BUBBLE_COLOR = (255, 255, 255)

# (文件名, 像素尺寸, size, scale)
VARIANTS = [
    ("Icon-40.png", 40, "20x20", "2x"),
    ("Icon-60.png", 60, "20x20", "3x"),
    ("Icon-58.png", 58, "29x29", "2x"),
    ("Icon-87.png", 87, "29x29", "3x"),
    ("Icon-80.png", 80, "40x40", "2x"),
    ("Icon-120.png", 120, "40x40", "3x"),
    ("Icon-120-marketing.png", 120, "60x60", "2x"),
    ("Icon-180.png", 180, "60x60", "3x"),
    ("Icon-1024.png", 1024, "1024x1024", "1x"),
]


def mix(start, end, ratio):
    return tuple(round(a + (b - a) * ratio) for a, b in zip(start, end))


def render_master() -> Image.Image:
    image = Image.new("RGB", (CANVAS, CANVAS), BUBBLE_COLOR)
    draw = ImageDraw.Draw(image)

    for y in range(CANVAS):
        draw.line([(0, y), (CANVAS, y)], fill=mix(TOP_COLOR, BOTTOM_COLOR, y / (CANVAS - 1)))

    # 白色对话气泡 + 尾巴
    draw.rounded_rectangle((232, 250, 792, 690), radius=130, fill=BUBBLE_COLOR)
    draw.polygon([(300, 640), (300, 812), (452, 690)], fill=BUBBLE_COLOR)

    # 气泡里的三个圆点
    for center_x in (392, 512, 632):
        draw.ellipse((center_x - 34, 436, center_x + 34, 504), fill=TOP_COLOR)

    return image


def main() -> None:
    ICONSET.mkdir(parents=True, exist_ok=True)
    master = render_master()

    for filename, pixels, _, _ in VARIANTS:
        icon = master if pixels == CANVAS else master.resize((pixels, pixels), Image.LANCZOS)
        icon.save(ICONSET / filename, format="PNG", optimize=True)
        print(f"wrote {ICONSET / filename} ({pixels}px)")

    entries = []
    for filename, _, size, scale in VARIANTS:
        idiom = "ios-marketing" if size == "1024x1024" else "iphone"
        entries.append(
            f'    {{"filename": "{filename}", "idiom": "{idiom}", "scale": "{scale}", "size": "{size}"}}'
        )

    contents = (
        "{\n"
        '  "images": [\n'
        + ",\n".join(entries)
        + "\n  ],\n"
        '  "info": {"author": "xcode", "version": 1}\n'
        "}\n"
    )
    (ICONSET / "Contents.json").write_text(contents, encoding="utf-8")
    print(f"wrote {ICONSET / 'Contents.json'}")


if __name__ == "__main__":
    main()
