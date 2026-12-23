# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Sheet of every SkyTok badge as the mod draws its chip: a circle with a diagonal gradient (top-left → bottom-right) and a
# white glyph. Glyphs here come from a Nerd Font, close to the SF Symbols the mod uses (not exact).
import sys
from PIL import Image, ImageDraw, ImageFont

NF = "/usr/share/fonts/TTF/CaskaydiaCoveNerdFont-Regular.ttf"
SANS = "/usr/share/fonts/noto/NotoSans-Regular.ttf"
SANSB = "/usr/share/fonts/noto/NotoSans-Bold.ttf"
B = [  # id, title, what for, glyph, colour 1, colour 2
 ("owner", "Owner", "Создатель SkyTok", "\U000f01a5", 0xFFD65A, 0xF0932B),
 ("developer", "Developer", "Пишет код SkyTok", "", 0x34D399, 0x0EA5E9),
 ("supporter", "Supporter", "Поддержал донатом", "", 0xFF7EB3, 0xC084FC),
 ("old", "Олд", "С первых версий", "", 0x60A5FA, 0x6366F1),
 ("bughunter", "Bug Hunter", "Сообщил о баге", "", 0x6EE7B7, 0x059669),
 ("tester", "Тестер", "Один из первых тестеров", "\U000f0093", 0xF29AF7, 0x1BC8FA),
 ("manager", "Менеджер", "Ведёт канал и чат", "\U000f0565", 0x5EEAD4, 0x3B82F6),
 ("helper", "Помощь в разработке", "Помог с разработкой", "\U000f10f1", 0xD6DEFF, 0x7C83E8),
 ("idea", "Фишка-дел", "Придумал фишку", "", 0xFDE68A, 0xF59E0B),
 ("media", "Медийка", "Рассказывает о SkyTok", "", 0xFF6A88, 0xFFB45E),
 ("friend", "Друг", "Друг создателя", "", 0x86EFAC, 0x22C55E),
 ("sweet", "Сладость", "Любимчик небесного", "", 0xFBCFE8, 0xF472B6),
 ("zhyrny", "Жырный СкайТокер", "Шуточный значок", "\U000f0a70", 0xFFD166, 0xF97316),
 ("promocoder", "Промокодер", "Активировал промокод", "", 0x93C5FD, 0x6366F1),
 ("promocoder_secret", "Секретный промокодер", "Нашёл секретный промокод", "", 0xC4B5FD, 0x7C3AED),
 ("artist", "Рисовальщик", "Его иконка в SkyTok", "", 0xF9A8D4, 0xA855F7),
 ("dolbaeb", "dolbaeb", "За всякое, по приколу", "\U000f01f7", 0xC2895B, 0x7C4A21),
 ("burgerking", "Бургер Кинг", "Начальник отдела KFC", "\U000f025a", 0xFBBF24, 0xDC2626),
]

def rgb(h): return ((h >> 16) & 255, (h >> 8) & 255, h & 255)

def chip(size, c1, c2, glyph):
    S = size * 4
    grad = Image.new("RGB", (S, S))
    a, b = rgb(c1), rgb(c2)
    px = grad.load()
    for y in range(S):
        for x in range(S):
            t = (x + y) / (2 * (S - 1))
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, S - 1, S - 1), fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(grad, (0, 0), mask)
    d = ImageDraw.Draw(out)
    f = ImageFont.truetype(NF, int(S * 0.52))
    bb = d.textbbox((0, 0), glyph, font=f)
    d.text(((S - (bb[2] - bb[0])) / 2 - bb[0], (S - (bb[3] - bb[1])) / 2 - bb[1]), glyph, font=f, fill=(255, 255, 255))
    return out.resize((size, size), Image.LANCZOS)

cols, cw, ch = 3, 470, 150
rows = (len(B) + cols - 1) // cols
W, H = cols * cw + 40, rows * ch + 150
img = Image.new("RGB", (W, H), (20, 18, 26))
d = ImageDraw.Draw(img)
d.text((30, 26), "Значки SkyTok", font=ImageFont.truetype(SANSB, 40), fill=(240, 240, 245))
d.text((30, 80), "Подпиши или нарисуй поверх, что поменять, и пришли обратно.", font=ImageFont.truetype(SANS, 22), fill=(170, 168, 180))
ft, fs, fid = ImageFont.truetype(SANSB, 24), ImageFont.truetype(SANS, 19), ImageFont.truetype(SANS, 16)
for i, (bid, title, what, g, c1, c2) in enumerate(B):
    x, y = 20 + (i % cols) * cw, 130 + (i // cols) * ch
    d.rounded_rectangle((x, y, x + cw - 16, y + ch - 16), radius=24, fill=(34, 31, 44))
    img.paste(c := chip(92, c1, c2, g), (x + 18, y + 20), c)
    d.text((x + 128, y + 22), title, font=ft, fill=(245, 245, 250))
    d.text((x + 128, y + 58), what, font=fs, fill=(185, 182, 195))
    d.text((x + 128, y + 90), f"{i + 1}. {bid}", font=fid, fill=(130, 128, 145))
img.save(sys.argv[1])
