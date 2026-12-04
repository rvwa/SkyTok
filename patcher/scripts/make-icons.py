# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
"""SkyStore icons (owner 04.12: the bag with a star, patcher/art/skystore-icon.jpg, 1024²) in every AppIcon size, the
in-app store mark (the inner rounded square), and SkyTok's own logo (the mod's cloud, build/appicon.png) for its card.
Usage: python3 make-icons.py <repo-root>   (needs Pillow)"""
import sys
from pathlib import Path

from PIL import Image

root = Path(sys.argv[1])
out = root / "patcher" / "Resources"
icon = Image.open(root / "patcher" / "art" / "skystore-icon.jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS)

sizes = {
    "AppIcon60x60@2x.png": 120, "AppIcon60x60@3x.png": 180,
    "AppIcon76x76@2x~ipad.png": 152, "AppIcon76x76~ipad.png": 76,
}
for name, px in sizes.items():
    icon.resize((px, px), Image.LANCZOS).save(out / name)

# The store's mark in the top bar: the blue rounded square of the icon (the app clips its corners itself).
mark = icon.crop((192, 192, 832, 832))
mark.resize((132, 132), Image.LANCZOS).save(out / "StoreMark@3x.png")
mark.resize((88, 88), Image.LANCZOS).save(out / "StoreMark@2x.png")

# SkyTok's card keeps the mod's cloud.
src = Image.open(root / "build" / "appicon.png").convert("RGB")
src.resize((180, 180), Image.LANCZOS).save(out / "Logo@3x.png")
src.resize((120, 120), Image.LANCZOS).save(out / "Logo@2x.png")
print("icons written to", out)
