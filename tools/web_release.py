"""Build (never upload) an isolated 守灯 Web release for the stock player."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory
from zipfile import ZIP_DEFLATED, ZipFile
import zlib

from horizon import BUILDER, ROOT, SOURCE, source_file, tool_file, verify

WASM = SOURCE / "build_agent_wasm/bin"

CDN = 'https://tapcode-sce.spark.xd.com/src/'
ENGINE = '1.42.5'
MANIFEST = 'dce100a9'


def crc(data):
    return f'{zlib.crc32(data):08x}'


def encode(value):
    return json.dumps(value, ensure_ascii=False, indent=2).encode('utf8')


def web_runtime():
    """Only the player schema is external. Binaries must come from this checkout."""
    verify()
    for name in ("UrhoXRuntime.js", "UrhoXRuntime.wasm", "version.json"):
        source_file(WASM / name)
    info = json.loads((WASM / "version.json").read_bytes())
    if not info.get("binary_hash") or not info.get("commit_hash"):
        raise SystemExit(f"Missing Web build identity in {WASM / 'version.json'}")
    print("Source Web runtime:", WASM, info["commit_hash"], info["binary_hash"])


def fetch(path, checksum):
    import requests
    response = requests.get(CDN + 'engine/' + path, timeout=90)
    response.raise_for_status()
    if crc(response.content) != checksum:
        raise ValueError(f'Engine checksum mismatch: {path}')
    return response.content


def stage_runtime(folder):
    # The stock player resolves JS, WASM and the optional single-thread data pack
    # from one base URL. Keep both variants together under the game version.
    manifest = json.loads(fetch(f'{ENGINE}/manifest-{MANIFEST}.json', MANIFEST))
    prelude = Path(__file__).with_name('webgpu_terrain.js').read_bytes() + b'\n'
    assets = folder / 'assets'
    assets.mkdir(parents=True)
    members = []
    for file in manifest['files']:
        uuid, ext = file['uuid'], file['ext']
        name = file['fs_path']
        if Path(name).name != name or not name.startswith("UrhoXRuntime"):
            raise ValueError(f'Unsupported Web runtime member: {name}')
        data = source_file(WASM / name).read_bytes()
        if ext == '.js':
            if file['fs_path'] == 'UrhoXRuntimeST.js':
                # The stock player consumes single_thread before handing arguments to Lua.
                data = b'window.Module.arguments.push("-vh-syncTerrain");\n' + data
            data = prelude + data
        file.update(hash=crc(data), size=len(data))
        (assets / f"{uuid}-{file['hash']}{ext}").write_bytes(data)
        members.append(json.dumps([uuid, file['fs_path'], file['hash']], separators=(',', ':')))

    metadata = manifest['metadata']
    metadata['total_size'] = sum(f['size'] for f in manifest['files'])
    metadata['groups']['default'].update(size=metadata['total_size'],
        hash=hashlib.sha256('\n'.join(sorted(members)).encode()).hexdigest())
    payload = encode(manifest)
    version = folder / ENGINE
    version.mkdir()
    (version / f'manifest-{crc(payload)}.json').write_bytes(payload)
    (version / 'version.json').write_bytes(encode({'format': 1, 'version': ENGINE, 'client': crc(payload)}))


def release(work):
    web_runtime()
    tool_file(BUILDER)
    tool_file(BUILDER.with_name("project_uploader.py"))
    for folder in ('.project', 'packages', 'scripts', 'assets'):
        shutil.copytree(ROOT / folder, work / folder,
                        ignore=shutil.ignore_patterns('*.py', '*.py.meta', '__pycache__', 'schedule-checks'))
    with (work / 'scripts/main.lua').open('ab') as entry:
        entry.write(b'\n' + Path(__file__).with_name('web_terrain.lua').read_bytes())
    settings = work / '.project/settings.json'
    config = json.loads(settings.read_bytes())
    config['sources']['engine'] = {'version': ENGINE}
    config['sources']['engine-res'] = {'version': ENGINE}
    config['sources']['engine-startup'] = {'version': '1.0.54'}
    settings.write_bytes(encode(config))
    # No native cooking in this Web pass. Do not discover a cooker via the environment.
    sys.path.insert(0, str(BUILDER.parent))
    from project_builder import ProjectBuilder
    builder = ProjectBuilder(work, platform="web", no_compress=True, force_7z=False, keep_versions=0)
    if not builder.build():
        raise RuntimeError("Source Web build failed")
    dist = work / 'dist'
    latest = json.loads((dist / 'latest.json').read_bytes())
    version = latest['version']
    folder = dist / version
    client = json.loads((folder / f"manifest-{latest['client']}.json").read_bytes())
    if (client['project_id'] != 'verdant-horizon' or client['target'] != 'client'
            or client['entry'] not in {f['fs_path'] for f in client['files']}):
        raise ValueError('Invalid Web client manifest or missing entry point')
    stage_runtime(folder / 'web-runtime')

    # Resolve against the official source at build time. Only the completed
    # package can point at the yet-to-be-published, project-local Web runtime.
    original = folder / f"engine-{latest['engine']}.json"
    source = json.loads(original.read_bytes())
    source['base_url'] = f"{CDN}{client['project_id']}/{version}/web-runtime/"
    payload = encode(source)
    latest['engine'] = crc(payload)
    (folder / f"engine-{latest['engine']}.json").write_bytes(payload)
    original.unlink()
    for path in [folder / 'version.json', dist / 'latest.json', dist / (version.split('.')[0] + '.x.x.json')]:
        path.write_bytes(encode(latest))


def export(work, directory):
    # The build tree also contains plaintext Lua. Use only the official HTTP file list.
    sys.path.insert(0, str(BUILDER.parent))
    from project_uploader import get_files_to_upload

    dist = work / 'dist'
    latest = json.loads((dist / 'latest.json').read_bytes())
    version = latest['version']
    files, _ = get_files_to_upload(str(dist), version)
    selected = {name for _, name in files}
    # The uploader warns but still returns a partial list if a referenced file is missing.
    for target in ('client', 'server'):
        manifest = json.loads((dist / version / f'manifest-{latest[target]}.json').read_bytes())
        for item in manifest['files']:
            name = 'assets/{uuid}-{hash}{ext}'.format(**item)
            if name not in selected:
                raise ValueError(f'Missing {target} asset: {name}')
            data = (dist / name).read_bytes()
            if len(data) != item['size'] or crc(data) != item['hash']:
                raise ValueError(f'Corrupt {target} asset: {name}')
            if name.endswith('.lua') and not data.startswith(b'TNND'):
                raise ValueError(f'Unexpected Lua payload: {name}')

    output = ROOT / '.amp/in/artifacts' / f"verdant-horizon-web-{version}-{latest['client']}"
    output.parent.mkdir(parents=True, exist_ok=True)
    if directory:
        # Keep this tree separate: the editor clears its version folder on every rebuild.
        stage = work / 'candidate'
        (stage / '.project').mkdir(parents=True)
        shutil.copyfile(work / '.project/project.json', stage / '.project/project.json')
        for path, name in files:
            dest = stage / 'dist' / name
            dest.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(path, dest)
        stage.rename(output)
    else:
        output = output.with_name(output.name + '.zip')
        with ZipFile(output, 'x', ZIP_DEFLATED, compresslevel=3) as package:
            package.write(work / '.project/project.json', '.project/project.json')
            for name in ('PlayWeb.cmd', 'tools/web_preview.py'):
                package.write(ROOT / name, name)
            for path, name in files:
                package.write(path, 'dist/' + name)
    print(f'Web candidate: {output}')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--directory', action='store_true', help='Stage .project and dist instead of a preview ZIP')
    args = parser.parse_args()
    scratch = ROOT / '.amp/in'
    scratch.mkdir(parents=True, exist_ok=True)
    with TemporaryDirectory(dir=scratch, prefix='vh-release-') as folder:
        release(Path(folder))
        export(Path(folder), args.directory)
