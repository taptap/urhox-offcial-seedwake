"""Serve a read-only Web build of this project without uploading it or changing dist."""
import argparse
import json
import os
import secrets
import subprocess
import threading
import webbrowser
import zlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory
from urllib.parse import urlsplit
from urllib.request import urlopen

ROOT = Path(__file__).resolve().parents[1]
PLAYER = 'https://tapcode-sce.spark.xd.com/src/web/'
PROJECT = json.loads((ROOT/'.project/project.json').read_text('utf-8-sig'))['project_id']
GAME = f'/{PROJECT}/'


def preview_files(dist, mount=''):
    # Serve exactly the client and Web runtime, never the build tree or original Lua.
    files = {}

    def include(name):
        path = (dist / name).resolve(strict=True)
        if not path.is_relative_to(dist):
            raise ValueError(f'Invalid client file: {name}')
        files[GAME + name] = path.read_bytes()
        return files[GAME + name]

    include('project.json')
    latest = json.loads((dist / 'latest.json').read_bytes())
    version = latest['version']
    runtime = f'{version}/web-runtime/'
    source = json.loads((dist / version / f"engine-{latest['engine']}.json").read_bytes())
    engine = json.loads(include(runtime + source['version'] + '/version.json'))
    for prefix, pointer in [('', latest), (runtime, engine)]:
        manifest = json.loads(include(f"{prefix}{pointer['version']}/manifest-{pointer['client']}.json"))
        for f in manifest['files']:
            include(f"{prefix}assets/{f['uuid']}-{f['hash']}{f['ext']}")

    # Only the in-memory pointer changes. The ZIP still targets the official game URL.
    source['base_url'] = mount + GAME + runtime
    payload = json.dumps(source).encode()
    latest['engine'] = f'{zlib.crc32(payload):08x}'
    files[GAME + f"{version}/engine-{latest['engine']}.json"] = payload
    for name in ['latest.json', 'latest@latest.json', f'{version}/version.json']:
        files[GAME + name] = json.dumps(latest).encode()
    return files


def player():
    with urlopen(PLAYER + 'index.html', timeout=15) as response:
        html = response.read().decode('utf8')
    script = '<script src="src/index.min.js"></script>'
    if script not in html:
        raise ValueError('Unexpected UrhoX Web player template')
    html = html.replace('<title>TapTap Maker</title>',
                        '<title>守灯 · KEEP THE LIGHT</title><link rel="icon" href="src/Logo.png">')
    html = html.replace('<div id="loading-percent">0%</div>', '''<div id="loading-percent">0%</div>
<div style="color:#c3cbd3;font-size:14px;text-align:center;line-height:1.7">
首次进入望船岬时，下载完成后还需约 1 分钟准备场景。<br>请保持此页面打开。</div>''')
    setup = '''<script>
const single = new URLSearchParams(location.search).get('single_thread') === '1';
const game = new URL('''+repr(PROJECT+'/')+''', location.href);
history.replaceState(null, '', location.pathname + '?game_url=' + game.href + '&game_revision=latest&skip_login'
    + (single ? '&single_thread=1' : ''));
</script>'''
    html = html.replace(script, setup + script).replace('"src/', f'"{PLAYER}src/')
    return html.encode('utf8')


class PreviewServer(ThreadingHTTPServer):
    # The HTTPS proxy fans out HTTP/2 streams into a burst of local connections.
    request_queue_size = 256


class Preview(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def do_GET(self):
        path = urlsplit(self.path).path
        data = self.server.files.get(path)
        if data is None:
            self.send_error(404)
            return
        mime = {'.js': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json'}
        self.send_response(200)
        self.send_header('Cross-Origin-Opener-Policy', 'same-origin')
        self.send_header('Cross-Origin-Embedder-Policy', 'require-corp')
        self.send_header('Referrer-Policy', 'no-referrer')
        self.send_header('X-Content-Type-Options', 'nosniff')
        self.send_header('Cache-Control', 'private, max-age=86400' if '/assets/' in path else 'no-store')
        self.send_header('Content-Type', 'text/html; charset=utf-8' if path.endswith('/') else
                         mime.get(Path(path).suffix, 'application/octet-stream'))
        self.send_header('Content-Length', str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def log_request(self, code='-', size='-'):
        if code != 200:
            super().log_request(code, size)


def serve_tailnet(server, mount):
    config = json.loads(subprocess.check_output(['tailscale', 'serve', 'status', '--json'])) or {}
    if any('8443' in item.get('TCP', {}) for item in [config, *config.get('Foreground', {}).values()]):
        raise SystemExit('Tailscale Serve port 8443 is already in use. Leave the existing route intact.')
    node = json.loads(subprocess.check_output(['tailscale', 'status', '--json', '--peers=false']))
    host = node['Self']['DNSName'].rstrip('.')
    if node['BackendState'] != 'Running' or not host:
        raise SystemExit('Connect Tailscale before starting a private preview.')
    threading.Thread(target=server.serve_forever, daemon=True).start()
    print(f'Private playtest: https://{host}:8443{mount}/ (Ctrl+C to stop)', flush=True)
    try:
        # Foreground Serve removes just this route when the preview exits.
        subprocess.run(['tailscale', 'serve', '--https=8443', str(server.server_port)], check=True)
    finally:
        server.shutdown()


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--tailnet', action='store_true', help='Preview over private Tailscale HTTPS')
    args = parser.parse_args()
    scratch = ROOT / '.amp/in'
    mount = ''
    if args.tailnet:
        scratch.mkdir(parents=True, exist_ok=True)
        key = scratch / 'vh-playtest.key'
        if not key.exists():
            key.write_text(secrets.token_urlsafe(18), encoding='ascii')
        mount = '/play-' + key.read_text(encoding='ascii').strip()
    if (ROOT / 'scripts/main.lua').is_file():
        from web_release import release
        scratch.mkdir(parents=True, exist_ok=True)
        with TemporaryDirectory(dir=scratch, prefix='vh-preview-') as folder:
            release(Path(folder))
            files = preview_files(Path(folder) / 'dist', mount)
    else:
        files = preview_files(ROOT / 'dist', mount)
    files['/'] = player()
    with urlopen(PLAYER + 'env.json', timeout=15) as response:
        files['/env.json'] = response.read()
    with PreviewServer(('127.0.0.1', int(os.getenv('PORT', '0'))), Preview) as server:
        server.files = {mount + path: data for path, data in files.items()}
        try:
            if args.tailnet:
                serve_tailnet(server, mount)
            else:
                url = f'http://127.0.0.1:{server.server_port}/'
                print(f'守灯 Web preview ready: {url} (Ctrl+C to stop)', flush=True)
                if 'PORT' not in os.environ:
                    webbrowser.open(url)
                server.serve_forever()
        except KeyboardInterrupt:
            pass
