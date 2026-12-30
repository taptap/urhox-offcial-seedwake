"""Read the material samplers after scene startup; XML alone cannot prove the GPU has mip levels."""
import argparse
import time
import re
import xml.etree.ElementTree as ET

import horizon


# Keep the quality target independent of the hints in the shaders under test.
ANISOTROPIC = {
    'Petal.pigment', 'Petal.detail_tex', 'PetalSilk.pigment', 'PetalSilk.detail_tex',
    'Slipway.lime', 'Slipway.relief',
    'Tideplate.copper', 'Tideplate.relief', 'Tideplate.lime', 'Tideplate.dial',
    'TideGuide.paint', 'TideGuide.wear', 'TideGuide.relief',
}


# The game replaces these after loading. The material holds what they fall back to.
RUNTIME = {('Tide', 'sea_tile')}


def bindings():
    assets = horizon.ROOT / 'assets'
    missing = ANISOTROPIC.copy()
    for path in sorted((assets / 'Materials').glob('*.xml')):
        material = ET.parse(path)
        shader = material.find('surfaceshader')
        if shader is None:
            continue
        source = assets / shader.attrib['name']
        code = source.read_text('utf8')
        # Shared sampler declarations can live in a local shader include.
        for include in re.findall(r'^\s*#include\s+"([^"/]+\.shaderinc)"', code, re.M):
            code += '\n' + (source.parent / include).read_text('utf8')
        code = re.sub(r'//[^\n]*|/\*.*?\*/', ' ', code, flags=re.S)
        for slot in material.findall('surfacetexture'):
            key, texture = slot.attrib['name'], slot.attrib['texture']
            decl = re.search(r'\bsampler\w+\s+' + re.escape(key) + r'\b([^;]*);', code)
            if not decl:
                raise ValueError(f'No sampler for {path.stem}.{key}')
            anisotropic = re.findall(r'\bfilter_\w+', decl[1]) == ['filter_linear_mipmap_anisotropic']
            if anisotropic:
                missing.discard(f'{source.stem}.{key}')
            yield (path.stem, key, texture, shader.attrib['name'],
                   'source_color' in decl[1], 'mipmap' in decl[1], anisotropic)
    if missing:
        raise SystemExit('Missing filter_linear_mipmap_anisotropic: ' + ', '.join(sorted(missing)))


def check():
    slots = [slot for slot in bindings() if slot[:2] not in RUNTIME]
    tag = 'CheckSamplingSource_' + str(time.time_ns())
    entry = horizon.CACHE / (tag + '.lua')
    output = horizon.CACHE / (tag + '.txt.samplers')
    horizon.CACHE.mkdir(exist_ok=True, parents=True)
    calls = [f'    surface("{name}", "{key}")' for name, key, *_ in slots]
    calls.extend(['    read("Terrain.A", mat("Headland"):GetTexture(TU_SPECULAR))',
                  '    read("Terrain.M", mat("Headland"):GetTexture(TU_EMISSIVE))'])
    slots.extend([('Terrain', 'A', 'Textures/Strata/Albedo.xml', '-', True, True, True),
                  ('Terrain', 'M', 'Textures/Strata/Mix.xml', '-', False, True, True)])
    output.unlink(missing_ok=True)
    with entry.open('x', encoding='utf8') as f:
        f.write('''require "main"
local update, frame = HandleUpdate, 0
local function mat(name) return cache:GetResource("Material", "Materials/"..name..".xml") end
function HandleUpdate(event, data)
    frame = frame + 1
    if frame <= 150 then update(event, data) end
    if frame == 154 then engine:Exit() end
    if frame ~= 150 then return end
    local log = File(require("Game.Options").log..".samplers", FILE_WRITE)
    local function read(slot, t, shader)
        assert(t, slot)
        local level = t.anisotropy
        if level == 0 then level = renderer:GetTextureAnisotropy() end
        log:WriteLine(string.format("%s %s %s %d %d %d %s %s %d", slot, t.name, tostring(t.sRGB),
            t.width, t.height, t.levels, shader or "-", tostring(t.filterMode == FILTER_ANISOTROPIC), level))
    end
    local function surface(name, key)
        local m = mat(name)
        read(name.."."..key, m:GetSurfaceTexture(key), m:GetSurfaceShader().name)
    end
''' + '\n'.join(calls) + '\n    log:Close()\nend\n')
    try:
        horizon.run(entry.relative_to(horizon.ROOT).as_posix(), tag,
                    ['-vh-camera=3', '-vh-mode=dusk', '-vh-at=8', '-vh-atlas', '-vh-clean'],
                    960, 540, limit=95, fit_client=True)
    finally:
        entry.unlink()
    horizon.check_capture_log(horizon.CACHE / (tag + '.log'), (horizon.CACHE / (tag + '.txt')).read_text('utf8'))
    errors = set()
    for binding, row in zip(slots, output.read_text('utf8').splitlines(), strict=True):
        name, key, path, shader, color, mip, anisotropic = binding
        label, actual, srgb, width, height, levels, loaded, texture_aniso, level = row.split()
        if (label, actual, srgb, loaded) != (name + '.' + key, path, str(color).lower(), shader):
            errors.add(f'{name}.{key}: expected {path}, sRGB={color}, shader={shader}, got {row}')
        # Surface hints override the texture filter. Terrain arrays use their own filter directly.
        if name == 'Terrain' and (texture_aniso != 'true' or int(level) != 8):
            errors.add(f'{label}: expected 8x anisotropic texture filtering, got {row}')
        elif anisotropic and int(level) < 4:
            errors.add(f'{label}: expected at least 4x anisotropic filtering, got {level}x')
        expected = max(int(width), int(height)).bit_length()
        if mip and int(levels) != expected:
            errors.add(f'{path}: {levels} mip levels, expected {expected}')
    if errors:
        raise SystemExit('\n'.join(sorted(errors)))
    print(f'{len(slots)} bindings checked, {sum(s[-2] for s in slots)} with mip filtering, '
          f'{sum(s[-1] for s in slots)} anisotropic')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.parse_args()
    check()
