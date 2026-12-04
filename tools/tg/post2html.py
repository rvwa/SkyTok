#!/usr/bin/env python3
# SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
# Telegram post widget HTML (t.me/<ch>/<n>?embed=1) -> Bot API HTML text, plus what kind of post it is.
import re, sys, json, html as H
def convert(s):
    m = re.search(r'class="tgme_widget_message_text[^"]*"[^>]*>(.*?)</div>', s, re.S)
    t = m.group(1)
    t = re.sub(r'<i class="emoji"[^>]*><b>(.*?)</b></i>', r'\1', t, flags=re.S)
    t = re.sub(r'<a href="([^"]*)"[^>]*>', lambda x: '<a href="%s">' % x.group(1), t)
    t = re.sub(r'<br\s*/?>', '\n', t)
    t = re.sub(r'<blockquote[^>]*expandable[^>]*>', '<blockquote expandable>', t)
    t = re.sub(r'<span class="tg-spoiler">(.*?)</span>', r'<tg-spoiler>\1</tg-spoiler>', t, flags=re.S)
    left = set(re.findall(r'</?([a-z-]+)', t)) - {'b','i','u','s','a','code','pre','blockquote','tg-emoji','tg-spoiler'}
    t = re.sub(r'&#(\d+);', lambda x: chr(int(x.group(1))), t)
    kind = 'caption' if re.search(r'tgme_widget_message_(photo|video|document|roundvideo|grouped)', s) else 'text'
    preview = 'tgme_widget_message_link_preview' in s
    return {'html': t, 'kind': kind, 'preview': preview, 'unknown_tags': sorted(left)}
if __name__ == '__main__':
    print(json.dumps(convert(open(sys.argv[1]).read()), ensure_ascii=False, indent=1))
