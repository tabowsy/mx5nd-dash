"""Draws the app icon (run once; the result is committed)."""
import math, pathlib
from PIL import Image, ImageDraw
S = 2048
im = Image.new("RGB", (S, S), "#0e0f10"); d = ImageDraw.Draw(im)
c = S / 2; cy = S * .56; R = S * .36
box = [c - R, cy - R, c + R, cy + R]
d.arc(box, 150, 330, fill="#f6f5f2", width=150)
d.arc(box, 330, 390, fill="#e0162b", width=150)
a = math.radians(318); n = (c + R * .80 * math.cos(a), cy + R * .80 * math.sin(a))
d.line([(c, cy), n], fill="#e0162b", width=70); d.ellipse([n[0]-35, n[1]-35, n[0]+35, n[1]+35], fill="#e0162b")
d.ellipse([c - 105, cy - 105, c + 105, cy + 105], fill="#f6f5f2")
im.resize((1024, 1024), Image.LANCZOS).save(pathlib.Path(__file__).resolve().parent.parent / "App/Assets.xcassets/AppIcon.appiconset/icon.png")
