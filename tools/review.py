"""Lightweight offline checks for the game and its three local prints.

No editor, recording, network access or scratch files. The render pass has
already decoded every frame. Here we verify the recorded stream hashes, the
capture's project fingerprint, the local scene graph and material bindings.
"""
from collections import Counter
from fractions import Fraction
from pathlib import Path
import hashlib
import json
import re
import xml.etree.ElementTree as ET

import check_text
import horizon

ROOT = horizon.ROOT
ART = ROOT / 'assets'
SCRIPTS = ROOT / 'scripts'
SCENE = ART / 'Scenes/Main.xml'


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def string(path):
    return path.read_text('utf8')


def check(condition, message):
    if not condition:
        raise ValueError(message)


def scene():
    horizon.verify()
    # --meta-only does not index the offline generators excluded by the project.
    project = ROOT / '.project'
    build = json.loads((project/'settings.json').read_text('utf-8-sig'))['build']
    generators = {f.resolve() for mask in build['asset_ignores'] if mask.startswith('../scripts/')
                  and mask.endswith('.py') for f in project.glob(mask)}
    files = [p for parent in (ART, SCRIPTS) for p in parent.rglob('*')
             if p.is_file() and p.suffix not in ('.meta', '.mjs', '.pyc') and p.name != '.luarc.json'
             and p not in generators]
    uids = {}
    for path in files:
        check(path.stat().st_size and path.suffix.lower() != '.vox', str(path))
        meta = Path(str(path) + '.meta')
        uid = json.loads(meta.read_text('utf-8-sig'))['uuid']
        check(uid and uid not in uids, f'Bad UUID in {meta} (other entry: {uids.get(uid)})')
        uids[uid] = path

    level = ET.parse(SCENE).getroot()
    nodes = list(level.iter('node'))
    check(len({n.get('id') for n in nodes+[level]}) == len(nodes)+1, 'Duplicate node id')
    components = list(level.iter('component'))
    check(len({c.get('id') for c in components}) == len(components), 'Duplicate component id')
    types = Counter(c.get('type') for c in components)
    cameras = [n.find('attribute[@name="Name"]').get('value') for n in nodes
               if n.find('component[@type="Camera"]') is not None
               and n.find('component[@type="DepthOfField"]') is not None]
    check(all(cameras.count('S'+str(i)) == 1 for i in range(1,9)), 'Missing or duplicate camera anchor')
    rects = [c for c in components if c.get('type') == 'Light'
             and c.find('attribute[@name="Light Type"][@value="Rect"]') is not None]
    check(rects, 'Missing rectangular lights')
    for name, kind, count, mask in [('ScreenGlow', 'Spot', 3, '2'), ('Violet1', 'Spot', 2, '8'),
                                    ('Violet-1', 'Rect', 1, '4')]:
        group = level.find(f'.//node/attribute[@name="Name"][@value="{name}"]/..')
        check(group is not None, f'Missing {name}')
        lights = group.findall('.//component[@type="Light"]')
        check(len(lights) == count, f'Unexpected light count in {name}')
        for light in lights:
            attrs = {a.get('name'): a.get('value') for a in light.findall('attribute')}
            check(attrs['Light Type'] == kind and attrs.get('Cast Shadows') == 'true'
                  and attrs.get('Light Mask') == mask, f'Invalid shadow light in {name}')
            if kind == 'Spot':
                # Wider cones lost their local shadow atlas pass in the runtime sweep.
                check(0 < float(attrs['Inner Cone Angle']) < float(attrs['Outer Cone Angle']) <= 74,
                      f'Unverified shadow cone in {name}')
    for key in ('WorldTerrain', 'WaterWorld', 'WaterBody', 'FFTWaterSurface', 'NavigationMesh',
                'ReflectionProbe', 'PhysicsWorld', 'SkyAtmosphere', 'VolumetricCloud',
                'SkyLightCapture', 'LocalFogVolume', 'GpuInstancedMesh', 'KawaiiPhysics'):
        check(types[key], f'Missing {key}')
    check(not any(name.startswith('Voxel') for name in types), 'Non-mesh component in scene')

    # Check resource names in scene ResourceRef/List values and material textures.
    refs = {v for attr in level.iter('attribute') for v in attr.get('value', '').split(';')
            if '/' in v}
    shaders = {p.relative_to(ART).as_posix() for p in ART.rglob('*.shader')}
    kernels = {v for v in shaders if re.search(r'\bshader_type\s+compute\b', (ART/v).read_text('utf8'))}
    bound = set()
    for mat in (ART/'Materials').rglob('*.xml'):
        root = ET.parse(mat).getroot()
        bound.update(s.attrib['name'] for s in root.iter('surfaceshader'))
        refs.update(e.attrib['texture'] for e in root.iter('surfacetexture'))
        refs.update(e.attrib['name'] for e in root if e.tag in ('texture', 'technique'))
    check(bound == shaders-kernels, f'Unresolved surface shaders: {bound ^ (shaders-kernels)}')
    scene_refs = len(refs)
    refs.update(bound)
    for image in (ART/'Textures').rglob('*.xml'):
        for child in ET.parse(image).iter('layer'):
            refs.add((image.parent/child.attrib['name']).relative_to(ART).as_posix())
    for effect in (ART/'Effects').glob('*.effect'):
        refs.update(e.attrib['material'] for e in ET.parse(effect).iter('Required'))
    def motion_refs(record):
        refs.update(record[key] for key in ('animation', 'blendSpace') if key in record)
        return record

    for file in (SCRIPTS/'FSM').iterdir():
        if file.suffix in ('.fsm', '.blendspace'):
            json.loads(string(file), object_hook=motion_refs)
    terrain = json.loads(string(ART/'WorldTerrain/world.json'))
    refs.add(terrain['globalMap']['path'])
    regions = terrain['regions']
    tiles = {regions['pathPattern'].format(x=x,z=z)
             for x in range(regions['countX']) for z in range(regions['countZ'])}
    index = json.loads(string(ART/'WorldTerrain/WorldPartition.json'))
    layer = next(s for s in index['streamingLayers'] if s['name'] == 'WorldTerrain')
    resources = set()
    for entry in layer['cells']:
        cell = json.loads(string(ART/entry))
        refs.update((entry, cell['sceneData']))
        resources.update(r['name'] for r in cell['resources'] if r['type'] == 'WorldTerrainRegionData')
    check(tiles == resources and len(tiles) == len(layer['cells']), 'Terrain index mismatch')
    refs.update(tiles)
    for cube in (ART/'Reflections').glob('*.xml'):
        refs.add((cube.parent/ET.parse(cube).getroot().attrib['name']).relative_to(ART).as_posix())
    check(all(not Path(r).anchor and '..' not in Path(r).parts for r in refs), 'Invalid resource path')
    external = sorted(r for r in refs if not (ART/r).is_file() and not (SCRIPTS/r).is_file())
    for ref in external:
        check(any((horizon.BIN/k/ref).is_file() for k in ('Data', 'CoreData')), f'Not found: {ref}')
    return dict(text=check_text.check(), scene=digest(SCENE), uuids=len(uids), scene_material_refs=scene_refs,
                references=len(refs), terrain_cells=len(tiles),
                builtin=external, shaders=len(bound), compute=len(kernels),
                nodes=len(nodes), components=types, rect_lights=len(rects))


def movies():
    # Only the recording tools need NumPy, SciPy and FFmpeg.
    import pipeline as studio
    from filmcheck import probe
    known = studio.current()
    check(len(known) == 4, 'Missing local prints or Projection.json')
    slate = json.loads(studio.string(studio.PV/studio.REGISTRY))
    check(slate['cinema']['scene_sha256'] == digest(studio.TARGET),
          'Main.xml has changed since filming')
    check(slate['source'] == studio.source_key(), 'Project has changed since filming')
    camera = slate['cinema']
    check(camera['starts'] == list(studio.STARTS) and camera['events'] == sorted(set(studio.LOCKS)-set(studio.BLOOMS)),
          'Cinematography markers disagree with the recording')
    check(camera['source_frames'] == slate['raw']['count'] == 4500 and
          camera['rail_fps'] == 60 and camera['slates'] == studio.SLATES, 'Incomplete raw capture')
    check(len(slate['raw']['bmp_sequence_sha256']) == 64 and
          not any(slate['raw']['luma_extremes']) and not slate['raw']['frozen_pairs'],
          'Source picture checks failed')
    check(len(slate['orchestra']['wave_sha256']) == slate['orchestra']['stems'] and
          {int(k):v for k,v in slate['audio']['locked_frames'].items()} == studio.LOCKS,
          'Soundtrack does not match the shot list')
    prints = {f['name']: f for f in slate['files']}
    for name, w, h, frames in [(studio.MASTER,3840,2160,4500), (studio.SHARE,1920,1080,4500),
                                (studio.CLIP,1080,1920,900)]:
        path = studio.PV/name
        streams = probe(path)['streams']
        video = next(s for s in streams if s['codec_type'] == 'video')
        sound = next(s for s in streams if s['codec_type'] == 'audio')
        check((video['width'], video['height'], int(video['nb_frames'])) == (w,h,frames), name)
        check(Fraction(video['avg_frame_rate']) == Fraction(video['r_frame_rate']) == 60, name)
        check(video['pix_fmt'] == 'yuv420p' and video['color_space'] == 'bt709', name)
        check(video['codec_name'] == 'h264' and video['profile'] == 'High', name)
        check(sound['codec_name'] == 'aac' and int(sound['sample_rate']) == 48000
              and int(sound['channels']) == 2, name)
        check(float(video['start_time']) == float(sound['start_time']) == 0., name)
        check(abs(float(video['duration']) - frames/60.) < .001, name)
        check(abs(float(sound['duration']) - frames/60.) < 1/60., name)
        check(known[name] == prints[name]['sha256'] and path.stat().st_size == prints[name]['bytes'], name)
        check(prints[name]['count'] == frames and prints[name]['pts'] == 'exact n/60' and not prints[name]['frozen_pairs'] and
              not any(prints[name]['luma_extremes']), f'Frame test failed: {name}')
        if name == studio.SHARE:
            check(path.stat().st_size < 25_000_000, name)
        with path.open('rb') as fp:
            header = fp.read(2*1024*1024)
        check(0 < header.find(b'moov') < header.find(b'mdat'), f'Missing faststart in {name}')
    return dict(take=slate['key'], source=slate['source'], sha256=known)


def run():
    if not __debug__:
        raise RuntimeError('Enable normal Python checks')
    summary = scene()
    summary.update(movies())
    print(json.dumps(summary, indent=2))
