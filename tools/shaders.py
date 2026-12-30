"""List the shader variants of a whole playthrough for scripts/Game/Shaders.lua.

python -B tools/shaders.py

Run it after changing a shader, a material or the engine. It plays the full tour,
the main line at the highest quality and the inspector, about twelve minutes, and
writes assets/ShaderList/Desktop.json. Vulkan and Direct3D 11 need the same
variants. --convert only rewrites the list from the last recording.
"""
import argparse
import collections
import json
import xml.etree.ElementTree as ET

import play

RUNS = [('tour', ['-vh-route=tour', '-vh-quality=medium']),
        ('main', ['-vh-route=express', '-vh-hud', '-vh-quality=high']),
        ('desk', ['-vh-route=studio', '-vh-quality=low'])]
LIST = play.ROOT / 'assets/ShaderList/Desktop.json'


def convert(source):
    names, defines = {}, {}
    seen, draws, kernels = set(), [], []

    def number(table, value):
        return table.setdefault(value, len(table) + 1)
    for e in ET.parse(source).getroot().iter('shader'):
        # The recorder keeps a trailing blank. The engine sorts the words itself.
        get = {k: ' '.join(v.split()) for k, v in e.attrib.items()}
        key = tuple(sorted(get.items()))
        if key in seen:
            continue
        seen.add(key)
        if 'cs' in get:
            kernels.append([number(names, get['cs']), number(defines, get.get('csdefines', ''))])
        else:
            draws.append([number(names, get['vs']), number(defines, get['vsdefines']),
                          number(names, get['ps']), number(defines, get['psdefines'])])
    LIST.parent.mkdir(exist_ok=True)
    data = {'names': list(names), 'defines': list(defines), 'draws': draws, 'kernels': kernels}
    LIST.write_text(json.dumps(data, separators=(',', ':')) + '\n', 'utf8', newline='\n')
    kinds = collections.Counter(n.split('/')[0] for n in names)
    print({'draws': len(draws), 'kernels': len(kernels), 'names': dict(kinds), 'bytes': LIST.stat().st_size})


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--convert', action='store_true')
    o = p.parse_args()
    source = play.CACHE / 'shaders.xml'
    if o.convert:
        return convert(source)
    source.unlink(missing_ok=True)
    # The game would compile the old list first, and the recorder would note that down too.
    old = LIST.read_bytes() if LIST.exists() else None
    LIST.unlink(missing_ok=True)
    try:
        for tag, flags in RUNS:
            play.run(play.BENCH, 'shaders_' + tag, ['-vh-shaders=' + source.as_posix(), *flags])
        convert(source)
    finally:
        if old and not LIST.exists():
            LIST.write_bytes(old)


if __name__ == '__main__':
    main()
