"""Local player outfit export and repeatable Vulkan sittings.

Run from the game root after Play.cmd --tailor --bake. The editor prefab
uses the builder's UUIDs. Native Main.xml stays usable with a raw -p launch.
"""
import argparse
import json
from pathlib import Path
import re
import xml.etree.ElementTree as ET

import horizon

ASSETS = horizon.ROOT / 'assets'
PREFAB = ASSETS / 'Prefabs/Neris.prefab'
SCENE = ASSETS / 'Scenes/Main.xml'
SLOTS = {
    'Neris': ['NerisSkin', 'NerisHair', 'NerisWeave', 'NerisGlaze', 'NerisHide', 'NerisFocus'],
    'Yulan': ['YulanSkin', 'YulanIris', 'YulanSail', 'YulanLining', 'YulanCrown', 'YulanNeck', 'YulanSilk', 'YulanTrim'],
    'Petal': ['PetalSkin', 'PetalIris', 'PetalSuit', 'PetalGear', 'PetalBraid', 'PetalTrim', 'PetalSilk', 'PetalLash'],
}


def outfit():
    """Splice only the engine-baked player skin. Leave the rest of the world byte intact."""
    receipt = horizon.CACHE/'Outfit.txt'
    receipt.unlink(missing_ok=True)
    horizon.run('_proc/Outfit.lua', 'Outfit', [], limit=60)
    report = receipt.read_text('utf8').strip()
    horizon.check_capture_log(horizon.CACHE/'Outfit.log', report)
    horizon.meta()

    def body(data):
        node, = [n for n in ET.fromstring(data).findall('node/node')
                 if n.find('attribute[@name="Name"][@value="Neris"]') is not None]
        return node

    original = SCENE.read_bytes()
    old = body(original)
    new = body((horizon.CACHE/'Outfit.xml').read_bytes())
    model = new.find('component[@type="AnimatedModel"]/attribute[@name="Model"]')
    assert report == 'VH/OUTFIT ' + model.get('value').split(';')[1]
    ids = {n.find('attribute[@name="Name"]').get('value'): n.get('id') for n in old.iter('node')}
    for node in new.iter('node'):
        node.set('id', ids.pop(node.find('attribute[@name="Name"]').get('value')))
    assert not ids
    for src, dst in zip(old.iter('component'), new.iter('component'), strict=True):
        assert src.get('type') == dst.get('type')
        dst.set('id', src.get('id'))
    old.tail = new.tail = None
    before, after = (ET.tostring(n, encoding='utf8', xml_declaration=False) for n in (old,new))
    assert original.count(before) == 1 and SCENE.read_bytes() == original
    if before != after:
        SCENE.write_bytes(original.replace(before, after))
    export_prefab()


def export_prefab():
    """Write the complete actor including the pose roots, secondary motion and
    linked geometry. Only replace project references. Preserve stock resources."""
    actor, = [n for n in ET.parse(SCENE).getroot().findall('node')
              if n.find('attribute[@name="Name"][@value="Trailblazer"]') is not None]
    actor.find('attribute[@name="Position"]').set('value', '0 0 0')
    assert len(actor.findall('.//component[@type="KawaiiPhysics"]')) == 3
    hero = actor.find('.//component[@type="AnimatedModel"]')
    key = Path(hero.find('attribute[@name="Model"]').get('value')).stem
    order = SLOTS[key]
    expected = ['Material'] + ['Materials/' + slot + '.xml' for slot in order]
    assert hero.find('attribute[@name="Material"]').get('value').split(';') == expected
    refs = {}
    for item in actor.iter('attribute'):
        if item.get('name') not in ('Model', 'Material'):
            continue
        kind, *resources = item.get('value').split(';')
        slots = []
        for resource in resources:
            if resource == 'Models/Box.mdl':
                slots.append(resource)
                continue
            path = ASSETS / resource
            assert path.is_file(), resource
            uid = json.loads(Path(str(path) + '.meta').read_text('utf-8-sig'))['uuid']
            assert uid and refs.setdefault(uid, resource) == resource
            slots.append('uuid://' + uid)
        item.set('value', ';'.join([kind] + slots))
    ET.indent(actor, space='    ')
    actor.tail = None
    data = ET.tostring(actor, encoding='utf-8', xml_declaration=True) + b'\n'
    PREFAB.parent.mkdir(exist_ok=True)
    if not PREFAB.is_file() or PREFAB.read_bytes() != data:
        PREFAB.write_bytes(data)
    assert PREFAB.read_bytes() == data
    surface = ET.parse(PREFAB).find('.//component[@type="AnimatedModel"]')
    back = surface.find('attribute[@name="Material"]').get('value').split(';')[1:]
    assert [refs[key.removeprefix('uuid://')] for key in back] == expected[1:]
    print('VH/PREFAB', PREFAB.name, len(refs), 'project UUIDs,', len(order), 'body slots, 3 physics sets')


def ride(tag):
    """Actual express route with both player and mount poses until dismount."""
    assert re.fullmatch('[A-Za-z0-9]+',tag)
    folder=horizon.CACHE
    if list(folder.glob(tag+'.*')) or list(folder.glob(tag+'_*.png')):
        raise FileExistsError('Choose a fresh ride name')
    args=['-vh-route=express','-vh-riding='+tag,'-vh-hud','-vh-proof='+(folder/tag).as_posix()]
    horizon.run('main.lua',tag,args,1920,1080,limit=145)
    notes=(folder/(tag+'.txt')).read_text('utf8')
    horizon.check_capture_log(folder/(tag+'.log'),notes)
    assert 'dismounted=true' in notes and (folder/(tag+'_4.png')).is_file()
    assert (folder/(tag+'.joints')).is_file()
    print(next(line for line in notes.splitlines() if line.startswith('VH/RIDING ')))


def capture(study, tag, only='', width=1920):
    if study not in ("rig","cycle","light","turn","trail"):
        raise ValueError(f"Unknown character study {study!r}")
    assert re.fullmatch('[A-Za-z0-9]+', tag)
    assert width % 16 == 0
    folder = horizon.CACHE
    if (folder / (tag + '.joints')).exists() or list(folder.glob(tag + '_*.png')):
        raise FileExistsError('Choose a fresh sitting name')
    args = ['-vh-study=' + study, '-vh-prefix=' + tag, '-vh-clean', '-vh-camera=1']
    if only:
        assert re.fullmatch('[A-Za-z0-9_]+', only)
        args.append('-vh-only=' + only)
    horizon.run('main.lua', tag, args, width, width * 9 // 16, limit=240)
    report = (folder / (tag + '.txt')).read_text('utf-8')
    horizon.check_capture_log(folder / (tag + '.log'), report)
    count = int(re.search(r'VH/ALBUM complete=(\d+)', report)[1])
    cards = re.findall(r'VH/STUDY (\w+) VH/NERIS', report)
    assert len(cards) == len(set(cards)) == count
    assert count == len(list(folder.glob(tag + '_*.png')))
    for name in cards:
        with (folder / (tag + '_' + name + '.png')).open('rb') as stream:
            header = stream.read(24)
        assert int.from_bytes(header[16:20], 'big') == width
        assert int.from_bytes(header[20:24], 'big') == width * 9 // 16
    print('VH/ALBUM', tag, count, 'shots and final bone transforms in', folder)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['outfit', 'prefab', 'rig', 'cycle', 'light', 'turn', 'ride', 'trail'])
    parser.add_argument('--tag', default='Neris')
    parser.add_argument('--only', default='')
    parser.add_argument('--width', type=int, default=1920)
    options = parser.parse_args()
    if options.action == 'prefab':
        export_prefab()
    elif options.action == 'outfit':
        outfit()
    elif options.action == 'ride':
        ride(options.tag)
    else:
        capture(options.action, options.tag, options.only, options.width)
