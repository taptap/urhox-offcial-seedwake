"""Rebake the viaduct, WorldTerrain, bark or reef maps with the local source runtime."""
import argparse
import time
import xml.etree.ElementTree as ET

from PIL import Image, ImageOps

import play


def pack_ground(maps):
    # WorldTerrain addresses +Z down the image; Graph normals use OpenGL's +V up.
    albedo, orm, normal = maps
    height = normal.getchannel('A')
    low, high = height.getextrema()
    if low == high:
        raise ValueError('Missing layer height in the baked normal map')
    albedo.putalpha(height)
    mix = Image.merge('RGBA', (normal.getchannel('R'), ImageOps.invert(normal.getchannel('G')),
                               orm.getchannel('G'), orm.getchannel('B')))
    if mix.getchannel('A').getextrema() != (0, 0):
        raise ValueError('Terrain minerals must be non-metallic')
    return {'A': albedo, 'M': mix}


def pack_viaduct(maps):
    # Keep colour opaque. The linear ORM has a spare channel for the independent stencil.
    albedo, orm, normal = maps
    mask = albedo.getchannel('A')
    if mask.getextrema() != (0, 255):
        raise ValueError('Incomplete stencil')
    orm.putalpha(mask)
    # RGB uploads lose their mip chain on Vulkan. Keep the opaque fourth channel.
    albedo.putalpha(255)
    return {'_albedo': albedo, '_orm': orm, '_normal': normal}


def pack_masked(maps):
    albedo, orm, normal = maps
    if albedo.getchannel('A').getextrema() != (0, 255) or orm.getchannel('B').getextrema() != (0, 0):
        raise ValueError('Expected a non-metallic surface with a full-range mask')
    relief = Image.merge('RGBA', (normal.getchannel('R'), ImageOps.invert(normal.getchannel('G')),
                                 orm.getchannel('G'), orm.getchannel('R')))
    return {'': relief, '_albedo': albedo}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--strata', action='store_true', help='Bake the four terrain layers instead of the viaduct')
    mode.add_argument('--bark', action='store_true', help='Bake cork, lichen and the packed bark relief')
    mode.add_argument('--reef', action='store_true', help='Bake coral cups with a polyp mask and packed relief')
    mode.add_argument('--deck', action='store_true', help='Bake the viaduct paving with ground shell and salt patches')
    args = parser.parse_args()
    ground = args.strata
    tag = 'Strata' if ground else 'Foliage' if args.bark else 'Reef' if args.reef else 'Tideforge'
    folder = play.ROOT / 'assets/Textures' / tag
    flags = ['-recompile_shader']
    if ground:
        pack = pack_ground
        material = ET.parse(play.ROOT / 'assets/Materials/Headland.xml')
        frequency = material.find("parameter[@name='WTDetail']").get('value').split()[0]
        flags.append('-vh-strata=' + frequency)
        sheets = ('Loam', 'Slate', 'Coral', 'Clay')
        for array, suffix in [('Albedo', 'A'), ('Mix', 'M')]:
            layers = ET.parse(folder / f'{array}.xml').findall('layer')
            if [layer.get('name') for layer in layers] != [s + suffix + '.png' for s in sheets]:
                raise ValueError(f'Unexpected layer order in {array}.xml')
    elif args.bark or args.reef or args.deck:
        pack = pack_masked
        flag, sheet = ('bark', 'Bast') if args.bark else ('reef', 'Calyx') if args.reef else ('deck', 'Slipway')
        flags.append('-vh-' + flag)
        sheets = (sheet,)
    else:
        pack = pack_viaduct
        sheets = ('TideBronze', 'TideSteel', 'TideEnamel')

    start = time.time()
    lines = play.run('_proc/Tideforge.lua', tag, flags, 640, 480, limit=150)
    receipt = play.CACHE / f'{tag}.txt'
    if (receipt.stat().st_mtime < start - 1 or 'VH/TIDEFORGE_OK' not in receipt.read_text('utf8')
            or any('ERROR:' in line or 'stack traceback:' in line for line in lines)):
        raise SystemExit(f'Graph bake failed; see {play.CACHE / (tag + ".log")}')

    maps = {}
    for sheet in sheets:
        raw = []
        for suffix in ('albedo', 'orm', 'normal'):
            path = play.CACHE / f'{sheet}_{suffix}.png'
            with Image.open(path) as src:
                channels = src.getextrema()[:3]
                if suffix == 'orm' and (ground or pack is pack_masked):
                    channels = channels[1:2] if ground else channels[:2]
                if (path.stat().st_mtime < start - 1 or src.size != (1024, 1024) or src.mode != 'RGBA'
                        or any(a == b for a, b in channels)):
                    raise ValueError(f'Incomplete GPU output: {path}')
                raw.append(src.copy())
        for suffix, image in pack(raw).items():
            maps[sheet + suffix] = image

    folder.mkdir(exist_ok=True)
    for name, image in maps.items():
        image.save(folder / f'{name}.png')
        if ground:  # Albedo.xml and Mix.xml configure the arrays, not individual layers.
            continue
        srgb = 'true' if name.endswith('_albedo') else 'false'
        (folder / f'{name}.xml').write_text(f'''<texture>
    <srgb enable="{srgb}" />
    <mipmap enable="true" />
    <filter mode="trilinear" />
    <address coord="u" mode="wrap" />
    <address coord="v" mode="wrap" />
</texture>
''', encoding='utf8', newline='\n')
    play.meta()


if __name__ == '__main__':
    main()
