"""Draws Sakina's launcher icons and native splash images.

The mark is the name سكينة in Reem Kufi Bold (SIL Open Font License, see
tool/brand/OFL-ReemKufi.txt), in ivory on the app's green. Every file is
written straight into android/, ios/ and assets/brand/, so no icon or splash
generator needs to run afterwards.

    python3 tool/generate_brand_assets.py

Needs Pillow built with libraqm, which shapes the Arabic letters.
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, features

ROOT = Path(__file__).resolve().parent.parent
FONT = ROOT / 'tool/brand/ReemKufi-wght.ttf'
RES = ROOT / 'android/app/src/main/res'
IOS = ROOT / 'ios/Runner/Assets.xcassets'
BRAND = ROOT / 'assets/brand'

IVORY = (250, 246, 236)
# The icon's green: lighter where the light falls, deeper at the edges.
LIGHT = (46, 138, 112)   # #2E8A70
DEEP = (22, 80, 63)      # #16503F, also the splash background
NIGHT = (12, 42, 33)     # #0C2A21, the splash background in dark mode
NIGHT_LIGHT = (31, 107, 87)  # #1F6B57

# Share of the visible icon the word spans, as on the plan page's preview.
WORD = 0.635

DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}


def word(size, width, colour):
    """The word, [width] pixels wide, centred on a transparent square."""
    font = ImageFont.truetype(str(FONT), 400)
    font.set_variation_by_axes([700])
    big = Image.new('L', (1600, 900), 0)
    ImageDraw.Draw(big).text((800, 450), 'سكينة', font=font, fill=255,
                             anchor='mm', direction='rtl', language='ar')
    big = big.crop(big.getbbox())
    h = round(big.height * width / big.width)
    mask = big.resize((round(width), h), Image.LANCZOS)
    out = Image.new('RGBA', (size, size), colour + (0,))
    layer = Image.new('RGBA', mask.size, colour + (255,))
    out.paste(layer, ((size - mask.width) // 2, (size - mask.height) // 2), mask)
    return out


def glow(size, light, deep, centre=0.32):
    """A soft radial light from above the middle, as on the plan's preview."""
    img = Image.new('RGB', (size, size), deep)
    d = ImageDraw.Draw(img)
    steps = max(64, size // 4)
    for i in range(steps, 0, -1):
        t = i / steps
        r = size * t
        c = tuple(round(light[k] * (1 - t) + deep[k] * t) for k in range(3))
        d.ellipse((size / 2 - r, size * centre - r, size / 2 + r, size * centre + r), fill=c)
    return img


def full_icon(size):
    img = glow(size, LIGHT, DEEP).convert('RGBA')
    img.alpha_composite(word(size, size * WORD, IVORY))
    return img


def circle_badge(size, diameter, light, deep, word_width):
    """A round badge on transparency: the icon as the splash shows it."""
    out = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    disc = glow(round(diameter), light, deep).convert('RGBA')
    mask = Image.new('L', disc.size, 0)
    ImageDraw.Draw(mask).ellipse((0, 0, disc.width - 1, disc.height - 1), fill=255)
    off = ((size - disc.width) // 2, (size - disc.height) // 2)
    out.paste(disc, off, mask)
    out.alpha_composite(word(size, word_width, IVORY))
    return out


def main():
    assert features.check('raqm'), 'Pillow needs libraqm to shape Arabic'

    for name, k in DENSITIES.items():
        # Legacy launcher icon (Android 7): the full square, rounded corners
        # left to the launcher.
        full_icon(round(48 * k)).save(RES / f'mipmap-{name}/ic_launcher.png')
        # Adaptive layers, 108dp. The XML insets them by 16%, so the drawable
        # spans 68% of the icon; of the 72dp a launcher shows, the word takes
        # WORD.
        fg = round(108 * k)
        span = 72 / (108 * 0.68)
        word(fg, fg * WORD * span, IVORY).save(RES / f'drawable-{name}/ic_launcher_foreground.png')
        word(fg, fg * WORD * span, (255, 255, 255)).save(RES / f'drawable-{name}/ic_launcher_monochrome.png')
        glow(fg, LIGHT, DEEP).save(RES / f'drawable-{name}/ic_launcher_background.png')
        # Android 12+ splash icon: 288dp, of which a 192dp circle shows.
        s12 = round(288 * k)
        for night in ('', 'night-'):
            word(s12, s12 * (192 / 288) * WORD, IVORY).save(RES / f'drawable-{night}{name}/android12splash.png')
        # Older Androids: the round icon, 128dp, in the middle of the green.
        sp = round(128 * k)
        circle_badge(sp, sp, LIGHT, DEEP, sp * WORD).save(RES / f'drawable-{name}/splash.png')
        circle_badge(sp, sp, NIGHT_LIGHT, NIGHT, sp * WORD).save(RES / f'drawable-night-{name}/splash.png')

    for folder, colour in (('drawable', DEEP), ('drawable-v21', DEEP),
                           ('drawable-night', NIGHT), ('drawable-night-v21', NIGHT)):
        Image.new('RGB', (1, 1), colour).save(RES / folder / 'background.png')

    # iOS: the full square without alpha; iOS rounds the corners itself.
    icons = IOS / 'AppIcon.appiconset'
    for f in icons.glob('Icon-App-*.png'):
        px = Image.open(f).size[0]
        full_icon(px).convert('RGB').save(f)
    launch = IOS / 'LaunchImage.imageset'
    for scale, suffix in ((1, ''), (2, '@2x'), (3, '@3x')):
        sp = 128 * scale
        circle_badge(sp, sp, LIGHT, DEEP, sp * WORD).save(launch / f'LaunchImage{suffix}.png')
        circle_badge(sp, sp, NIGHT_LIGHT, NIGHT, sp * WORD).save(launch / f'LaunchImageDark{suffix}.png')
    bg = IOS / 'LaunchBackground.imageset'
    Image.new('RGB', (1, 1), DEEP).save(bg / 'background.png')
    Image.new('RGB', (1, 1), NIGHT).save(bg / 'darkbackground.png')

    # Sources, for the store listing and anyone regenerating by hand.
    full_icon(1024).save(BRAND / 'icon.png')
    word(1024, 1024 * WORD * 72 / (108 * 0.68), IVORY).save(BRAND / 'icon_foreground.png')
    glow(1024, LIGHT, DEEP).save(BRAND / 'icon_background.png')
    circle_badge(512, 512, LIGHT, DEEP, 512 * WORD).save(BRAND / 'splash.png')
    word(1152, 1152 * (192 / 288) * WORD, IVORY).save(BRAND / 'splash_android12.png')


if __name__ == '__main__':
    main()
