"""Take the pictures of the README again, from the game as it is now.

python -B tools/gallery.py            all of them, about seven minutes
python -B tools/gallery.py crab home  only these

Needs Pillow. Writes docs/captures/<name>.jpg, a second title and inspector with the
English texts, and preview.png. What each picture shows is in scripts/_proc/Gallery.lua.
"""
import argparse
import shutil
import uuid

from PIL import Image

import play

STORY = ('cape', 'ride', 'reef', 'hall', 'crab', 'home')
FRONT = ('title', 'inspector')
COVER = 'ride'


def shoot(tag, names, *flags):
    folder = play.CACHE / f'gallery_{uuid.uuid4().hex[:8]}'
    folder.mkdir(parents=True)
    play.run(play.BENCH, tag, ['-vh-gallery=' + folder.as_posix(), '-vh-only=' + '_'.join(names),
                               '-vh-quality=high', *flags], fit_client=True)
    for name in names:
        image = Image.open(folder / f'{name}.png').convert('RGB')
        assert image.size == (1920, 1080), (name, image.size)
        yield name, image
    shutil.rmtree(folder)


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('names', nargs='*', help=' '.join(STORY + FRONT))
    names = p.parse_args().names or STORY + FRONT
    if unknown := set(names) - set(STORY + FRONT):
        p.error('no such picture: ' + ' '.join(sorted(unknown)))
    out = play.ROOT / 'docs/captures'
    out.mkdir(parents=True, exist_ok=True)

    def keep(name, image):
        path = out / f'{name}.jpg'
        image.resize((1600, 900), Image.LANCZOS).save(path, quality=88, optimize=True, progressive=True)
        print(path.relative_to(play.ROOT).as_posix(), path.stat().st_size // 1024, 'KB')
    if story := [n for n in STORY if n in names]:
        for name, image in shoot('gallery_story', story, '-vh-route=express'):
            keep(name, image)
            if name == COVER:
                image.save(play.ROOT / 'preview.png', optimize=True)
    if front := [n for n in FRONT if n in names]:
        for language, suffix in (('zh', ''), ('en', '.en')):
            for name, image in shoot('gallery_' + language, front, '-vh-lang=' + language):
                keep(name + suffix, image)


if __name__ == '__main__':
    main()
