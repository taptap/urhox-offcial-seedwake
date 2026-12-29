"""Launch the local game or one of its reproducible, project-scoped production passes."""
import argparse
import datetime as dt
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parents[1]
PROJECT = "keep-the-light"
# A daily engine build is independent of the optional Python tools and manuals.
# Engine and tool roots come from the environment or an untracked urhox.local.json:
# {"engine": "C:/UrhoX/urhox-engine", "tools": "C:/UrhoX/UrhoXEditor"}
# Without either, both are looked up next to this project folder.
_LOCAL = ROOT / "urhox.local.json"
_PATHS = json.loads(_LOCAL.read_text("utf-8-sig")) if _LOCAL.is_file() else {}


def _root(variable, key, fallback):
    value = os.environ.get(variable) or _PATHS.get(key) or str(ROOT.parent / fallback)
    return Path(value).expanduser().resolve()


SOURCE = _root("URHOX_ENGINE", "engine", "urhox-engine")
BIN = SOURCE / "build_agent/bin"
RUNTIME = BIN / "UrhoXRuntime.exe"
# An explicitly selected editor checkout may still have a nested engine.
DATA_ROOT = SOURCE / "bin"
if not DATA_ROOT.is_dir() and (SOURCE / "engine/bin").is_dir():
    DATA_ROOT = SOURCE / "engine/bin"
TOOLS = _root("URHOX_TOOLS", "tools", "UrhoXEditor")
BUILDER = TOOLS / "tools/project-tools/project_builder.py"
KIT = TOOLS / "ai-dev-kit"
TERRAIN = BIN / "WorldTerrainCLI.exe"
CACHE = ROOT / ".cache/verdant"
GAME = ROOT.as_posix()
os.chdir(ROOT)
os.environ.update(PYTHONUTF8="1", PYTHONDONTWRITEBYTECODE="1")

def source_file(path):
    if not path.is_file() or not path.resolve().is_relative_to(SOURCE):
        raise SystemExit(f"Missing or external engine file: {path}. "
                         "Set URHOX_ENGINE or the \"engine\" key in urhox.local.json.")
    return path


def tool_file(path):
    if not path.is_file() or not path.resolve().is_relative_to(TOOLS):
        raise SystemExit(f"Missing or external development tool: {path}. "
                         "Set URHOX_TOOLS or the \"tools\" key in urhox.local.json.")
    return path


def verify():
    """Validate the selected native build and its own resource directories."""
    if not __debug__:
        raise SystemExit("Run without Python optimization to keep project checks enabled.")
    source_file(RUNTIME)
    for name in ("Data", "CoreData", "Autoload"):
        expected = DATA_ROOT / name
        if not expected.is_dir() or (BIN / name).resolve() != expected.resolve() or not expected.resolve().is_relative_to(SOURCE):
            raise SystemExit(f"Expected {BIN / name} to link to {expected}. Check URHOX_ENGINE.")
    source_file(DATA_ROOT / "Data/urhox-libs/Rendering/TextureBaker/Graph.lua")
    assert json.loads((ROOT/'.project/project.json').read_text('utf-8-sig'))["project_id"] == PROJECT
    engine = json.loads((ROOT/'.project/engine.json').read_text('utf-8-sig'))
    temporal = engine["shadows"]["temporal"]
    assert engine["rendering"]["pipeline"] == "deferred" and engine["rendering"]["hdr_enabled"]
    assert temporal["enabled"] and temporal["static_cache"] and temporal["max_atlas_bytes"] == 268435456
    assert engine["shadows"]["cluster_local"]["enabled"]
    assert not engine['rendering'].get('voxel') and not engine.get('sdf',{}).get('enabled')
    return RUNTIME


def build_identity(runtime):
    """Record today's binary, never require yesterday's digest."""
    import hashlib
    stat = runtime.stat()
    with runtime.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    return dict(sha256=digest, bytes=stat.st_size,
                modified=dt.datetime.fromtimestamp(stat.st_mtime).astimezone().isoformat())


def doctor():
    runtime = verify()
    print("Project:", ROOT, "\nEngine:", SOURCE, "\nRuntime:", runtime)
    print("Binary:", json.dumps(build_identity(runtime)))
    cache = SOURCE / "build_agent/CMakeCache.txt"
    if cache.is_file():
        for line in cache.read_text("utf8", errors="replace").splitlines():
            if line.startswith(("CMAKE_BUILD_TYPE:", "URHO3D_LIB_TYPE:")):
                print(line)
    for name in ("Data", "CoreData", "Autoload"):
        print(name, (BIN / name).resolve())
    for name, path in (("AI Dev Kit", KIT / "AGENTS.md"), ("Builder", BUILDER),
                       ("Preview", BUILDER.with_name("build_lite_manifest.py")), ("Terrain", TERRAIN)):
        print(name, path, "available" if path.is_file() else "optional, missing")


def meta():
    tool_file(BUILDER)
    print("Builder:", BUILDER, flush=True)
    subprocess.run([sys.executable, '-B', str(BUILDER), '--project', str(ROOT), '--meta-only'], check=True)

def build():
    """Build the source preview index without switching Runtime to packaged startup."""
    verify()
    tool_file(BUILDER)
    tool_file(BUILDER.with_name("build_lite_manifest.py"))
    sys.path.insert(0, str(BUILDER.parent))
    import build_lite_manifest as lite
    from project_builder import ProjectBuilder
    print("Builder:", BUILDER, flush=True)
    builder = ProjectBuilder(ROOT, meta_only=True)
    if not builder.build():
        raise SystemExit("Local asset scan failed")
    # Reuse the builder's local index. The generic lite scanner also resolves
    # remote package indexes, which the native source game does not need.
    config = lite.load_debug_config(ROOT)
    roots = lite.declared_asset_roots(config.config_dir, ((d, d) for d in config.asset_dirs))
    entries = []
    for resource in builder.ctx.uuid_to_resource.values():
        path = Path(resource.origin_path)
        stat = path.stat()
        version = lite.compute_version_tag(stat.st_mtime_ns, stat.st_size)
        entries.append((resource.fs_path, path, resource.uuid, resource.ext, resource.refs, version))
    manifest = lite.assemble_preview_manifest(config, ROOT, lite.debug_asset_dirs(ROOT, roots), entries)
    manifest["sources"] = {}  # This index describes local files only.
    output = lite.default_manifest_path(ROOT, mode=lite.PREVIEW_MODE)
    if manifest.get("warnings"):
        raise SystemExit(f'Preview index warnings: {manifest["warnings"][:3]}')
    from review import scene
    print(json.dumps(scene(), indent=2))
    lite.write_manifest(manifest, output)
    print("Source preview manifest:", output, len(manifest["files"]), "resources")


def tailor():
    verify()
    studio = ROOT / 'scripts/_proc/atelier'
    if not studio.is_dir():
        raise SystemExit('--tailor needs the private character fitting tools. '
                         'The repository ships the baked Petal outfit.')
    blender = Path(r'C:\Program Files\Blender Foundation\Blender 5.2\blender.exe')
    version = subprocess.check_output([str(blender), '--version'], encoding='utf8')
    assert version.startswith('Blender 5.2.'), 'Pinned toolchain requires Blender 5.2'
    for name in ('Surfaces.py','Bind.py'):
        subprocess.run([sys.executable,'-B',str(studio/name)],check=True)
    subprocess.run([str(blender),'--background','--factory-startup','--python-exit-code','9',
                    '-P',str(studio/'Neris.py')],check=True)
    for name in ('Transfer.py','Motion.py'):
        subprocess.run([sys.executable,'-B',str(studio/name)],check=True)
    meta()

class CaptureFault(RuntimeError):
    """An explicit engine or script error has already disqualified this take."""


def check_capture_log(log, report):
    issues=[x for x in (log.read_bytes().decode('utf8','backslashreplace')+'\n'+report).splitlines()
            if re.search(r'ERROR:|stack traceback:|VH/ABORT|[Ff]ailed to compile|Temporal shadow atlas needs|could not apply the project.s engine.json',x)]
    if issues:
        raise CaptureFault('\n'.join(issues[:5]))


def run(entry, tag, extra, w=1920, h=1080, interactive=False, limit=0, *, fit_client=False):
    """The OS process handle identifies the same process for the lifetime of the child."""
    runtime = verify()
    CACHE.mkdir(exist_ok=True, parents=True)
    log = CACHE / (tag + ".log")
    # Load only this engine's resources. Never mount the whole build tree.
    autoload = ";".join(folder.as_posix() for folder in (DATA_ROOT, DATA_ROOT / "Autoload"))
    identity = build_identity(runtime)
    for artifact in (".build/debug/manifest.json", "dist/latest.json", "offline.json"):
        if (ROOT / artifact).is_file():
            raise SystemExit(f"{artifact} would override source directories. Move that build output out of this project first.")
    standalone = DATA_ROOT == SOURCE / "bin"
    if standalone:
        project_flag = "-project=" + GAME
        # -project mounts asset_dirs (including scripts/) and applies engine.json.
        # Private capture and generated entries live outside the mounted roots.
        script = entry
        if entry.startswith((".cache/verdant/", "tools/")):
            script = (ROOT / entry).as_posix()
        elif entry.startswith("scripts/"):
            script = entry[len("scripts/"):]
        project_args = [project_flag, "-ap", (DATA_ROOT / "Autoload").as_posix()]
    else:
        project_flag = "-engine_project=" + GAME
        script = entry if entry.startswith(".cache/verdant/") else "scripts/" + entry
        project_args = [project_flag, "-tapcode_dir="+GAME, "-tool_mode", "-ap", autoload,
                        "-project_dir="+GAME+"/assets", "-skip_login"]
    cmd = [str(runtime), script, *project_args, "-w", "-x", str(w), "-y", str(h),
           "-use_local_res=only", "-deferred", "-renderertype", "vulkan",
           "-vh-root="+GAME, "-vh-log="+(CACHE/(tag+".txt")).as_posix(), "-log", "info", *extra]
    print("守灯 |", runtime, identity["sha256"], entry, w, h, flush=True)
    with log.open('wb') as out:
        p = subprocess.Popen(cmd, cwd=ROOT, stdout=out, stderr=subprocess.STDOUT,
                             creationflags=subprocess.CREATE_NO_WINDOW)
        start = dt.datetime.now().astimezone()
        record = dict(project=GAME, pid=p.pid, started=start.isoformat(), exe=str(runtime),
                      binary=identity, engine=str(SOURCE), entry=entry, tag=tag, args=extra, width=w, height=h)
        with (CACHE/'runs.jsonl').open('a', encoding='utf8') as f:
            f.write(json.dumps(record)+'\n')
        print("Runtime", p.pid, start.isoformat(), "log", log.relative_to(ROOT), flush=True)
        observer=None
        try:
            if entry=='main.lua' and '-vh-meter' in extra:
                from telemetry import Recorder
                observer=Recorder(p,log,start.timestamp())
            if entry=='main.lua' or fit_client:
                from runtime_window import resize
                resize(p,w,h,interactive)
            if any(x.startswith('-vh-director=') for x in extra):
                receipt=CACHE/(tag+'.txt')
                last=''
                while True:
                    try:
                        rc=p.wait(timeout=20.)
                        break
                    except subprocess.TimeoutExpired:
                        if limit and time.time()-start.timestamp()>limit:
                            raise
                        # A failed Start() can leave a live window with no future frames.
                        # Test the same concrete faults as the final verifier. A lengthy
                        # shader compile or an expensive frame alone is never a failure.
                        lines=receipt.read_bytes().decode('utf8','backslashreplace') if receipt.is_file() else ''
                        check_capture_log(log,lines)
                        if lines:
                            for line in reversed(lines.splitlines()):
                                if line.startswith('VH/ROLL '):
                                    if line!=last: print(line,flush=True)
                                    last=line
                                    break
            else:
                rc = p.wait(timeout=limit or None)
        except (KeyboardInterrupt, subprocess.TimeoutExpired, CaptureFault):
            import psutil
            if p.poll() is None:
                check = psutil.Process(p.pid)
                if (Path(check.exe()) == runtime and abs(check.create_time()-start.timestamp()) < 3
                        and project_flag in check.cmdline() and p.poll() is None):
                    p.terminate()
                    p.wait()
            raise
        finally:
            if observer: observer.close()
    print("exit",rc, "elapsed",round((dt.datetime.now().astimezone()-start).total_seconds(),2), flush=True)
    lines=log.read_bytes().decode('utf-8',errors='backslashreplace').splitlines()
    report=[x for x in lines if re.search(r'VH/|ERROR|Error:|stack traceback|FATAL|exception',x)]
    for s in (report[-32:] or lines[-8:]): print(s[:550])
    receipt=CACHE/(tag+".txt")
    body = ""
    if receipt.exists() and receipt.stat().st_mtime > start.timestamp()-1:
        body = receipt.read_text("utf-8")
        print(body[-1250:])
    if rc: raise SystemExit(rc)
    check_capture_log(log, body)
    return lines

def survey_probes(tag='prism', raw_only=False):
    folder=CACHE/'probe-raw'
    folder.mkdir(exist_ok=True, parents=True)
    args=['-vh-survey='+folder.as_posix(),'-vh-camera=3','-vh-mode=dusk','-vh-at=3','-vh-atlas',
          '-vh-clean','-vh-trace']
    start=time.time()
    logs=run('main.lua',tag,args,limit=65)
    body=(CACHE/(tag+'.txt')).read_text('utf-8')
    assert not any('ERROR:' in x or 'stack traceback' in x for x in logs+body.splitlines())
    assert len(re.findall('^VH/PROBE ',body,re.M))==18 and 'VH/EXIT' in body
    for name in ('Archive','Foundry','Causeway'):
        for face in range(6):
            out=folder/f'Mirror_{name}_{face}.f32'
            assert out.stat().st_mtime>start-1 and out.stat().st_size==256*256*16
    if not raw_only:
        subprocess.run([sys.executable,'-B',str(ROOT/'scripts/_proc/Prefilter.py')],check=True)
        meta()

def requested_record(tag,started):
    record=CACHE/(tag+'.txt')
    if not record.is_file() or record.stat().st_mtime<started-1: return False
    messages=record.read_text('utf8').splitlines()
    return messages.count('VH/REQUEST_RECORD')==1 and 'VH/EXIT after final present' in messages


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--size',default='1920x1080')
    ap.add_argument('--kit', nargs='?', const='AGENTS.md', help='Read a file from the source AI Dev Kit')
    ap.add_argument('--doctor', action='store_true', help='Verify and print local source tools and resource paths')
    ap.add_argument('--check-assets', action='store_true', help='Validate scene and assets independently of archived movies')
    ap.add_argument('--check',action='store_true',help='Check the baked scene, local assets and recorded movies without launching the game')
    ap.add_argument('--bake',action='store_true')
    ap.add_argument('--tailor',action='store_true',help="Maintainers only: refit the source character with the private fitting tools")
    ap.add_argument('--meta',action='store_true')
    ap.add_argument('--build', action='store_true', help='Build a source preview index and check scene references')
    ap.add_argument('--record-pv',action='store_true',help='Shoot and verify the 4K, 1080p and portrait editions')
    ap.add_argument('--keep-rushes',action='store_true',help='Retain this take for detailed editorial review')
    ap.add_argument('--resume-pv',default='',help='Finish an existing verified take, e.g. VH_1234abcdef56')
    ap.add_argument('--survey-probes',action='store_true',help="Capture three local HDR probes and convolve GGX mip chains")
    ap.add_argument('--raw-only',action='store_true')
    ap.add_argument('--shot', help="name of PNG in docs/captures/Mn or .cache/verdant")
    ap.add_argument('--frame',type=int,default=150)
    ap.add_argument('--camera',type=int,choices=range(1,9))
    ap.add_argument('--milestone',help='Optional folder name under docs/captures')
    ap.add_argument('--mode',default='')
    ap.add_argument('--tag',default='')
    ap.add_argument('--limit',type=int,default=0)
    ops,other=ap.parse_known_args()
    if ops.kit is not None:
        path = (KIT / ops.kit).resolve()
        if not path.is_relative_to(KIT.resolve()) or path.suffix.lower() != ".md":
            ap.error("--kit requires a Markdown path within the source AI Dev Kit")
        print(tool_file(path).read_text("utf-8-sig"))
        return
    if ops.doctor:
        doctor()
        return
    if ops.check_assets:
        from review import scene
        print(json.dumps(scene(), indent=2))
        return
    if ops.check:
        from review import run as check_release
        check_release()
        return
    if ops.record_pv or ops.resume_pv:
        from pipeline import record
        record(ops.keep_rushes,ops.resume_pv)
        return
    if ops.build: build(); return
    if ops.meta: meta(); return
    if ops.survey_probes:
        tag=ops.tag or 'prism'
        assert re.fullmatch('[A-Za-z0-9_-]+',tag)
        survey_probes(tag,ops.raw_only)
        return
    if ops.tailor:
        tailor()
        if not ops.bake: return
    if ops.bake:
        if not (CACHE/'coast/headland.raw').exists():
            subprocess.run([sys.executable,'-B',str(ROOT/'scripts/_proc/Coast.py'),'--height-only'],check=True)
        start=time.time()
        logs=run('_proc/Bake.lua','bake',other,limit=ops.limit or 180)
        receipt=CACHE/'bake.txt'
        if any('ERROR' in line for line in logs) or not receipt.exists() or receipt.stat().st_mtime<start or 'VH/BAKED' not in receipt.read_text('utf-8'):
            raise SystemExit("Bake failed; do not capture the previous scene")
        from neris import export_prefab
        meta()
        export_prefab()
        return
    width,height=map(int,ops.size.lower().split('x'))
    flags=[]
    if ops.camera: flags+=['-vh-camera='+str(ops.camera)]
    if ops.mode: flags+=['-vh-mode='+ops.mode]
    tag=ops.tag or ops.shot or ('metrics_'+str(time.time_ns()) if '-vh-meter' in other else 'play')
    if not re.fullmatch('[A-Za-z0-9_-]+',tag):
        raise ValueError("Invalid capture tag")
    # On Windows a shot label and an instrumented pass can differ only in case.
    # Preserve the timing columns, log and matching runtime receipt together.
    if any((CACHE / (tag + suffix)).exists() for suffix in ('.frames','.hw','.views')):
        if ops.tag or ops.shot:
            raise FileExistsError(f"Timing run already present for {tag}. Use a fresh --tag.")
        tag='play_'+str(time.time_ns())
    entry='main.lua'
    if ops.shot:
        assert re.fullmatch('[A-Za-z0-9_-]+',ops.shot)
        if ops.milestone and not re.fullmatch('[A-Za-z0-9_-]+',ops.milestone):
            ap.error('--milestone must be a simple folder name')
        folder=ROOT/'docs/captures'/ops.milestone if ops.milestone else CACHE
        folder.mkdir(parents=True,exist_ok=True)
        shot=folder/(ops.shot+'.png')
        if ops.frame < 1:
            ap.error("--frame must be positive")
        if DATA_ROOT == SOURCE / "bin":
            entry='tools/runtime_shot.lua'
            flags+=['-vh-shot='+shot.as_posix(),'-vh-frame='+str(ops.frame),'-vh-clean']
        else:
            flags+=['-screenshot='+shot.as_posix(),'-screenshot-frame='+str(ops.frame),'-vh-clean']
    started=time.time()
    # Runtime tokenizes commas even inside a single argv value. Keep all camera axes intact.
    other=[token.replace(',', '_') if token.startswith(('-vh-eye=', '-vh-aim=')) else token for token in other]
    lines=run(entry,tag,flags+other,width,height,
              not ops.shot and ('-vh-meter' in other or not any(arg.startswith('-vh-route=') for arg in other)),
              ops.limit or (150 if ops.shot else 0), fit_client=bool(ops.shot))
    if not ops.shot and requested_record(tag,started):
        from pipeline import record
        record(ops.keep_rushes)
        return
    if ops.shot:
        assert shot.exists() and shot.stat().st_size>1000 and shot.stat().st_mtime>started-1, "No new capture"
        text=(CACHE/(tag+".txt")).read_text('utf-8')
        issues=[x for x in lines+text.splitlines() if 'ERROR:' in x or 'stack traceback:' in x]
        if issues or 'VH/READY' not in text: raise SystemExit('Frame not accepted: '+str(issues[:2]))
        print(shot)
    if ops.shot or any(arg.startswith('-vh-route=') for arg in other):
        body=(CACHE/(tag+".txt")).read_text('utf8')
        if not re.search(r"^VH/VIEW %d(?:\.0)?x%d(?:\.0)?$" % (width,height),body,re.M):
            if not ops.shot or ops.frame >= 70:
                raise SystemExit("Runtime did not confirm the requested backbuffer dimensions")
        if not ops.shot:
            bad=[a for a in lines+body.splitlines() if "ERROR:" in a or "stack traceback:" in a]
            if bad: raise SystemExit('Session error: '+str(bad[:3]))
            if any(a in ('-vh-route=express','-vh-route=tour') for a in other):
                if 'VH/JOURNEY finished=true' not in body or 'VH/END elapsed=' not in body:
                    raise SystemExit("Traversal incomplete")

if __name__=='__main__':
    main()
