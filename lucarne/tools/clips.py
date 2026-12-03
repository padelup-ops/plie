"""LUCARNE : monte les clips courts pour les réseaux (TikTok, Reels, Shorts) à partir des rushes du simulateur.

Les rushes viennent du workflow « Lucarne - clips » (branche ci-lucarne-clips) : de vraies parties de football jouées
par le robot. Chaque clip est recadré en vertical 1080 x 1920, reçoit ses accroches à l'écran et un carton de fin.
La piste son est vide : la musique s'ajoute au moment de poster.

python3 lucarne/tools/clips.py <dossier des rushes> <fr|en> [dossier de sortie]
Les instants de coupe (début, durée) se choisissent en regardant les rushes : ils changent à chaque tournage.
"""
import subprocess, sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..')
FONT = os.path.join(ROOT, 'pince', 'tools', 'fonts', 'Fredoka-Bold.woff')
ICON = os.path.join(ROOT, 'clapet', 'tools', 'site', 'lucarne', 'icon.png')
W, H = 1080, 1920
GOLD, CHALK = (255, 215, 94), (245, 247, 242)

def fit(text, size, width=940):
    f = ImageFont.truetype(FONT, size)
    while f.getlength(text) > width and size > 30:
        size -= 4; f = ImageFont.truetype(FONT, size)
    return f

def caption(lines, path, y=1180):
    """Une accroche : une ou deux lignes, la première dorée, sur une ombre douce."""
    im = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    shade = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d, ds = ImageDraw.Draw(im), ImageDraw.Draw(shade)
    top = y
    for k, text in enumerate(lines):
        f = fit(text, 92 if k == 0 else 70)
        w = f.getlength(text)
        ds.text(((W - w) / 2, top + 6), text, font=f, fill=(0, 0, 0, 230))
        d.text(((W - w) / 2, top), text, font=f, fill=(GOLD if k == 0 else CHALK) + (255,), stroke_width=5, stroke_fill=(10, 20, 14, 255))
        top += f.size + 18
    shade = shade.filter(ImageFilter.GaussianBlur(14))
    Image.alpha_composite(shade, im).save(path)

def endcard(lines, path):
    im = Image.new('RGBA', (W, H), (9, 24, 16, 255))
    d = ImageDraw.Draw(im)
    for r in range(900, 0, -6):
        a = int(70 * (1 - r / 900))
        d.ellipse((W / 2 - r, 520 - r * 0.7, W / 2 + r, 520 + r * 0.7), fill=(24 + a // 3, 70 + a, 44 + a // 2, 255))
    icon = Image.open(ICON).convert('RGBA').resize((300, 300))
    mask = Image.new('L', (300, 300), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, 300, 300), 66, fill=255)
    im.paste(icon, ((W - 300) // 2, 560), mask)
    f = fit('Lucarne', 150); d.text(((W - f.getlength('Lucarne')) / 2, 900), 'Lucarne', font=f, fill=CHALK + (255,))
    top = 1090
    for k, text in enumerate(lines):
        f = fit(text, 70 if k == 0 else 56)
        d.text(((W - f.getlength(text)) / 2, top), text, font=f, fill=(GOLD if k == 0 else CHALK) + (255,))
        top += f.size + 26
    im.convert('RGB').save(path)

def build(src, start, length, caps, end, out):
    """caps : [(début, fin, [lignes])] en secondes du clip. end : lignes du carton de fin."""
    inputs = ['-ss', str(start), '-t', str(length), '-i', src]
    chain = '[0:v]crop=1242:2208:0:36,scale=1080:1920:flags=lanczos,fps=60,setsar=1[v0]'
    last = 'v0'
    for k, (a, b, lines) in enumerate(caps):
        png = f'{out}.cap{k}.png'; caption(lines, png)
        inputs += ['-loop', '1', '-t', str(length), '-i', png]
        chain += f";[{last}][{k + 1}:v]overlay=0:0:enable='between(t,{a},{b})'[v{k + 1}]"
        last = f'v{k + 1}'
    card = f'{out}.end.png'; endcard(end, card)
    n = len(caps) + 1
    inputs += ['-loop', '1', '-t', '2.2', '-i', card]
    chain += f";[{n}:v]fps=60,setsar=1,fade=t=in:st=0:d=0.25[e];[{last}][e]concat=n=2:v=1:a=0[v]"
    total = length + 2.2
    cmd = ['ffmpeg', '-v', 'error', '-y'] + inputs + ['-f', 'lavfi', '-t', str(total), '-i', 'anullsrc=r=44100:cl=stereo',
           '-filter_complex', chain, '-map', '[v]', '-map', f'{n + 1}:a', '-c:v', 'libx264', '-preset', 'medium', '-crf', '20',
           '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '96k', '-movflags', '+faststart', '-shortest', out]
    subprocess.run(cmd, check=True)
    folder = os.path.dirname(out) or '.'
    for f in os.listdir(folder):
        if f.startswith(os.path.basename(out) + '.'): os.remove(os.path.join(folder, f))
    print(out, round(os.path.getsize(out) / 1e6, 1), 'Mo')

# Les deux clips de chaque langue : (rush, début, durée, accroches, nom). Les instants sont ceux du tournage du 3 décembre.
CLIPS = {
    'en': (['You are the ball.', 'Free on the App Store'], [
        ('foot-1-5.mov', 12.6, 13.0, [(0.2, 3.2, ['You are the ball.']), (3.6, 8.0, ['Fill the gauge.', 'Unleash the fire shot.']), (9.0, 12.8, ['How far can you go?'])], 'lucarne-clip-fire-en.mp4'),
        ('foot-2-2.mov', 9.5, 16.0, [(0.2, 3.4, ["You're not a player.", "You're the ball."]), (4.2, 8.6, ['Dodge. Jump. Shoot.']), (10.0, 15.6, ['Every goal,', 'a tougher team.'])], 'lucarne-clip-goals-en.mp4'),
    ]),
    'fr': (["Le ballon, c'est toi.", "Gratuit sur l'App Store"], [
        ('foot-1-5.mov', 11.0, 13.5, [(0.2, 3.2, ["Le ballon, c'est toi."]), (3.6, 8.0, ['Remplis la jauge.', 'Lâche la frappe de feu.']), (9.2, 13.2, ["Jusqu'où iras-tu ?"])], 'lucarne-clip-feu-fr.mp4'),
        ('foot-2-2.mov', 10.0, 16.0, [(0.2, 3.4, ["Tu n'es pas un joueur.", 'Tu es le ballon.']), (4.2, 8.6, ['Esquive. Saute. Frappe.']), (10.0, 15.6, ['À chaque but,', "l'équipe se renforce."])], 'lucarne-clip-buts-fr.mp4'),
    ]),
}

if __name__ == '__main__':
    rushes, lang = sys.argv[1], sys.argv[2]
    out = sys.argv[3] if len(sys.argv) > 3 else '.'
    os.makedirs(out, exist_ok=True)
    end, clips = CLIPS[lang]
    for rush, start, length, caps, name in clips:
        build(os.path.join(rushes, rush), start, length, caps, end, os.path.join(out, name))
