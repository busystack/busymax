#!/usr/bin/env python3
"""Build an exact committed release in an isolated checkout; never publish."""
from __future__ import annotations

import argparse
import base64
import codecs
import contextlib
import ctypes
import hashlib
import importlib.util
import json
import os
import platform
from pathlib import Path
import re
import select
import selectors
import shlex
import shutil
import signal
import stat
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

import yaml

PRIVACY = 'https://busystack.org/privacy-busymax'
SNAPCRAFT_VERSION = '9.3.0'
FLUTTER_VERSION = '3.50.4'
DART_VERSION = '3.14.4'
SUBREAPER = False
INTERRUPTS = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
PUBLIC_KEYS = {'MICROSOFT_OAUTH_CLIENT_ID', 'MICROSOFT_OAUTH_AUTHORITY_TENANT',
               'BUSYMAX_MICROSOFT_OAUTH_CLIENT_ID'}
SYNTHETIC = {'managed.apps.googleusercontent.com','later.apps.googleusercontent.com','fixture.apps.googleusercontent.com','original.apps.googleusercontent.com','owned.apps.googleusercontent.com','synthetic-public-secret','synthetic-managed-project','11111111-1111-1111-1111-111111111111','33333333-3333-3333-3333-333333333333','55555555-5555-5555-5555-555555555555',
             'busymax-ci-managed.apps.googleusercontent.com',
             'synthetic-ci-public-secret', 'busymax-ci-managed',
             '44444444-4444-4444-4444-444444444444',
             'busymax-ci-original.apps.googleusercontent.com',
             '22222222-2222-2222-2222-222222222222'}


class ReleaseError(Exception):
    """Messages are fixed descriptions and never credential values."""


class ReleaseInterrupted(BaseException):
    def __init__(self, signum):
        self.signum = signum


@contextlib.contextmanager
def ignore_interrupts():
    previous = {sig: signal.signal(sig, signal.SIG_IGN) for sig in INTERRUPTS}
    try:
        yield
    finally:
        for sig, handler in previous.items():
            signal.signal(sig, handler)


@contextlib.contextmanager
def release_signals():
    global SUBREAPER
    # PR_SET_CHILD_SUBREAPER. Only the standalone CLI owns all its children.
    require(ctypes.CDLL(None).prctl(36, 1, 0, 0, 0) == 0, 'Cannot supervise release descendants.')
    SUBREAPER = True

    def interrupt(signum, frame):
        raise ReleaseInterrupted(signum)
    previous = {}
    try:
        for signum in INTERRUPTS:
            previous[signum] = signal.signal(signum, interrupt)
        yield
    finally:
        SUBREAPER = False
        for signum, handler in previous.items():
            signal.signal(signum, handler)


def require(condition, message):
    if not condition:
        raise ReleaseError(message)


def unique_fields(pairs):
    obj = dict(pairs)
    require(len(obj) == len(pairs), 'Duplicate configuration field.')
    return obj


def read_object(path):
    try:
        require(path.is_file() and path.stat().st_size <= 65536,
                'Configuration must be a regular JSON file smaller than 64 KiB.')
        value = json.loads(path.read_text(encoding='utf-8'), object_pairs_hook=unique_fields)
        require(isinstance(value, dict), 'Configuration must contain a JSON object.')
        return value
    except (OSError, ValueError):
        raise ReleaseError('Cannot read a valid JSON configuration.') from None


def google_configuration(selection, source):
    selection = selection.resolve()
    if selection.is_dir():
        candidates = sorted(selection.glob('*.json'))
        require(len(candidates) == 1,
                'Select one explicit Google Desktop JSON; directory selection is ambiguous or empty.')
        selection = candidates[0].resolve()
    require(not selection.is_relative_to(source.resolve()),
            'Keep the downloaded Google JSON outside the source repository.')
    value = read_object(selection)
    require(isinstance(value.get('installed'), dict) and
            'web' not in value and 'type' not in value,
            'Google configuration must be an installed Desktop OAuth client.')
    installed = value['installed']
    fields = {key: installed.get(key) for key in ('client_id', 'client_secret', 'project_id')}
    require(all(isinstance(v, str) and v.strip() for v in fields.values()),
            'Google Desktop JSON requires client ID, client secret and project metadata.')
    require(re.fullmatch(r'[A-Za-z0-9_-]+\.apps\.googleusercontent\.com', fields['client_id']) and
            re.fullmatch(r'[a-z][a-z0-9-]{4,62}[a-z0-9]', fields['project_id']) and
            re.fullmatch(r'[A-Za-z0-9_-]{1,4096}', fields['client_secret']),
            'Google Desktop configuration is invalid.')
    require(not any(v.strip() in SYNTHETIC for v in fields.values()),
            'Synthetic CI configuration cannot produce a production release.')
    return {'BUSYMAX_GOOGLE_OAUTH_CLIENT_ID': fields['client_id'],
            'BUSYMAX_GOOGLE_OAUTH_CLIENT_SECRET': fields['client_secret'],
            'BUSYMAX_GOOGLE_OAUTH_PROJECT_ID': fields['project_id'],
            'BUSYMAX_PRIVACY_POLICY_URL': PRIVACY}


def public_configuration(path):
    if path is None:
        return {}
    values = read_object(path)
    require(set(values) <= PUBLIC_KEYS,
            'Local public configuration accepts only Microsoft public client/authority settings.')
    require(all(isinstance(v, str) and v.strip() for v in values.values()),
            'Supplied local public configuration is incomplete.')
    for key in ('MICROSOFT_OAUTH_CLIENT_ID', 'BUSYMAX_MICROSOFT_OAUTH_CLIENT_ID'):
        if key in values:
            require(re.fullmatch(r'[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}', values[key]),
                    'Supplied Microsoft public client ID is invalid.')
    if 'MICROSOFT_OAUTH_AUTHORITY_TENANT' in values:
        tenant = values['MICROSOFT_OAUTH_AUTHORITY_TENANT']
        require(tenant in ('common', 'consumers', 'organizations') or
                re.fullmatch(r'[0-9a-fA-F]{8}(?:-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}', tenant),
                'Supplied Microsoft authority is invalid.')
    require(not any(v.strip() in SYNTHETIC for v in values.values()),
            'Synthetic CI configuration cannot produce a production release.')
    return values


class OutputRedactor:
    """Retain any suffix that could become a credential in the next read."""
    def __init__(self, values):
        self.values = sorted({encoded for value in values if value
                              for encoded in (value, base64.b64encode(value.encode()).decode())},
                             key=len, reverse=True)
        self.pattern = re.compile('|'.join(re.escape(value) for value in self.values)) if self.values else None
        self.pending = ''

    def feed(self, text, *, final=False):
        text = self.pending + text
        boundary = len(text)
        if not final:
            for value in self.values:
                start = text.find(value[0], max(0, len(text) - len(value) + 1))
                while start >= 0:
                    if value.startswith(text[start:]):
                        boundary = min(boundary, start)
                        break
                    start = text.find(value[0], start + 1)
            # A complete shorter match may overlap the retained longer prefix.
            if self.pattern:
                for match in self.pattern.finditer(text):
                    if match.start() < boundary < match.end():
                        boundary = match.start()
                        break
        self.pending = text[boundary:]
        safe = text[:boundary]
        return self.pattern.sub('[redacted]', safe) if self.pattern else safe


def owned_processes(process):
    """Include separate process groups and sessions adopted by the CLI."""
    processes = {}
    for path in Path('/proc').glob('[0-9]*/stat'):
        try:
            name, fields = path.read_text(errors='replace').rsplit(')', 1)
            fields = fields.split()
            pid = int(path.parent.name)
            processes[pid] = (int(fields[1]), int(fields[3]), fields, name.split('(', 1)[1])
        except (OSError, ValueError, IndexError):
            continue
    owned = {pid for pid, (_, sid, _, _) in processes.items() if sid == process.pid}
    # The single-command CLI acts as a Linux child subreaper. A daemon that
    # calls setsid() and outlives its parent is reparented here, not to init.
    if SUBREAPER:
        owned.update(pid for pid, (ppid, *_) in processes.items() if ppid == os.getpid())
    while True:
        children = {pid for pid, (ppid, *_) in processes.items() if ppid in owned}
        if children <= owned:
            break
        owned.update(children)
    rows = []
    for pid in sorted(owned):
        parent, _, fields, name = processes[pid]
        if fields[0] == 'Z':
            if SUBREAPER and parent == os.getpid() and pid != process.pid:
                with contextlib.suppress(ChildProcessError):
                    os.waitpid(pid, os.WNOHANG)
            continue
        wait = '?'
        with contextlib.suppress(OSError):
            wait = Path(f'/proc/{pid}/wchan').read_text().strip()
        rows.append((pid, f'pid={pid} state={fields[0]} '
                     f'cpu={(int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK"):.1f}s '
                     f'rss={int(fields[21]) * os.sysconf("SC_PAGE_SIZE") // 1024}KiB '
                     f'wait={wait} name={name!r}'))
    return rows


def signal_owned(process, signum):
    # No argv or environment in process diagnostics. Signal individual extra
    # sessions too, never an inherited process group outside the command.
    for pid, _ in reversed(owned_processes(process)):
        with contextlib.suppress(ProcessLookupError):
            os.kill(pid, signum)


def run(args, cwd, *, log=None, redactions=(), label=None, progress_interval=30, env=None,
        idle_timeout=600, step_timeout=3600, grace=5, capture=True, quiet=False):
    """Stream sanitized output. Only requested small command results are buffered."""
    args = [str(a) for a in args]
    redactions = tuple(redactions)
    redactor = OutputRedactor(redactions)
    decoder = codecs.getincrementaldecoder('utf-8')(errors='replace')
    captured = []
    started = last_output = time.monotonic()
    scrub = OutputRedactor(redactions)

    def sanitize(text):
        return scrub.feed(text, final=True)

    command = shlex.join([sanitize(arg) for arg in args])
    title = sanitize(label or Path(args[0]).name)
    with contextlib.ExitStack() as stack:
        stream = stack.enter_context(log.open('a', encoding='utf-8')) if log is not None else None

        pipe = sys.stdout is sys.__stdout__ and stat.S_ISFIFO(os.fstat(sys.stdout.fileno()).st_mode)
        blocked = False

        def emit(safe):
            nonlocal blocked
            if safe:
                if stream is not None:
                    stream.write(safe)
                    stream.flush()
                if blocked:
                    return
                if pipe:
                    # A paused log consumer must not block the watchdog. The
                    # private log is flushed first, including on backpressure.
                    data = safe.encode('utf-8')
                    for offset in range(0, len(data), select.PIPE_BUF):
                        if not select.select([], [sys.stdout], [], min(grace, idle_timeout))[1]:
                            blocked = True
                            raise ReleaseError('Release output reader stopped draining the pipe.')
                        os.write(sys.stdout.fileno(), data[offset:offset + select.PIPE_BUF])
                else:
                    sys.stdout.write(safe)
                    sys.stdout.flush()

        def output(data, *, final=False):
            text = decoder.decode(data, final=final)
            if capture and quiet:
                captured.append(text)  # Private machine output, never a diagnostic.
            if not quiet:
                safe = redactor.feed(text, final=final)
                if capture:
                    captured.append(safe)
                emit(safe)

        emit(f'\n[release] Starting {title}: {command}\n')
        with selectors.DefaultSelector() as selector:
            def drain(wait):
                nonlocal last_output
                for key, _ in selector.select(wait):
                    data = os.read(key.fd, 65536)
                    if data:
                        last_output = time.monotonic()
                        output(data)
                    else:
                        selector.unregister(key.fileobj)

            def report(now):
                space = shutil.disk_usage((env or {}).get('TMPDIR', cwd)).free >> 20
                emit(f'\n[release] {title}: pid={process.pid} elapsed={now-started:.1f}s '
                     f'last-output={now-last_output:.1f}s ago exit={process.poll()} temp-free={space}MiB\n')
                for _, description in owned_processes(process):
                    emit(sanitize(f'[release] {description}\n'))

            # Defer cancellation until Popen has returned a usable child handle.
            pending = []
            previous = {sig: signal.signal(sig, lambda number, frame: pending.append(number))
                        for sig in INTERRUPTS}
            process = None
            try:
                try:
                    process = subprocess.Popen(args, cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                                               stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                               start_new_session=True, umask=0o022)
                    stack.callback(process.stdout.close)
                finally:
                    for sig, handler in previous.items():
                        signal.signal(sig, handler)
                if pending:
                    raise ReleaseInterrupted(pending[0])
                os.set_blocking(process.stdout.fileno(), False)
                selector.register(process.stdout, selectors.EVENT_READ)
                emit(f'[release] {title}: pid={process.pid}, session={process.pid}\n')
                next_progress = started + progress_interval
                exited = None
                while True:
                    now = time.monotonic()
                    status = process.poll()
                    if status is not None:
                        if status:
                            raise ReleaseError(f'Release step failed: {title} (exit {status}).')
                        if not selector.get_map() and not owned_processes(process):
                            break
                        if exited is None:
                            exited = now
                        if now - exited >= grace:
                            report(now)
                            raise ReleaseError(f'{title} left a running descendant or open output pipe.')
                    if now - last_output >= idle_timeout or now - started >= step_timeout:
                        report(now)
                        reason = 'output idle' if now - last_output >= idle_timeout else 'elapsed time'
                        raise ReleaseError(f'{title} exceeded its {reason} limit.')
                    if now >= next_progress:
                        report(now)
                        next_progress = now + progress_interval
                    drain(min(0.25, next_progress - now, idle_timeout - (now - last_output),
                              step_timeout - (now - started)))
                output(b'', final=True)
            except BaseException:
                if process is None:
                    raise
                with ignore_interrupts():
                    with contextlib.suppress(OSError, ReleaseError):
                        emit(f'\n[release] Stopping {title}: pid={process.pid}\n')
                    signal_owned(process, signal.SIGTERM)
                    deadline = time.monotonic() + grace
                    while time.monotonic() < deadline:
                        if process.poll() is not None and not owned_processes(process):
                            break
                        with contextlib.suppress(OSError, ReleaseError):
                            drain(0.1)
                    signal_owned(process, signal.SIGKILL)
                    with contextlib.suppress(subprocess.TimeoutExpired):
                        process.wait(timeout=grace)
                    # Drain buffered failure diagnostics without letting a
                    # writer keeping a pipe open extend cleanup indefinitely.
                    deadline = time.monotonic() + grace
                    with contextlib.suppress(OSError, ReleaseError):
                        while selector.get_map() and selector.select(0) and time.monotonic() < deadline:
                            drain(0)
                        output(b'', final=True)
                        emit(f'\n[release] Stopped {title}: exit={process.poll()} '
                             f'elapsed={time.monotonic()-started:.1f}s\n')
                    owned_processes(process)  # Reap adopted zombies.
                raise
        emit(f'\n[release] Finished {title}: pid={process.pid} exit={process.returncode} '
             f'elapsed={time.monotonic()-started:.1f}s\n')
    result = ''.join(captured)
    return result if quiet else result.strip()


def source_gate(source, revision, version, *, execute=None):
    execute = execute or run
    require(re.fullmatch(r'[0-9a-f]{40}', revision), 'Supply an exact 40-character source revision.')
    require(re.fullmatch(r'\d+\.\d+\.\d+', version), 'Supply an exact release version.')
    require(execute(['git', 'rev-parse', 'HEAD'], source) == revision,
            'Source HEAD does not match the requested revision.')
    require(not execute(['git', 'status', '--porcelain', '--untracked-files=all'], source, quiet=True),
            'Official releases require a clean, committed source checkout.')
    branch = execute(['git', 'branch', '--show-current'], source)
    require(branch in ('main', f'release/v{version}'), 'Source is not the intended release branch or main.')
    execute(['git', 'fetch', '--no-tags', 'origin', 'refs/heads/main'], source)
    main = execute(['git', 'rev-parse', 'FETCH_HEAD'], source)
    require(re.fullmatch(r'[0-9a-f]{40}', main), 'Cannot verify the fetched main revision.')
    execute(['git', 'merge-base', '--is-ancestor', main, revision], source)
    android = execute(['git', 'show', f'{main}:android/app/build.gradle.kts'], source, quiet=True)
    previous = re.search(r'^\s*versionCode\s*=\s*(\d+)\s*$', android, re.M)
    require(previous, 'Cannot verify the main Android version code.')
    return int(previous[1]) + (main != revision)


def checkout_gate(root, version, secret, minimum_code, execute):
    paths = execute(['git', 'ls-files', '-z'], root, quiet=True)
    for name in filter(None, paths.split('\0')):
        path = root / name
        require(not private_name(path) and path.name != 'pubspec_overrides.yaml',
                'A local credential, override or configuration file is tracked by Git.')
        require(path.is_file() and not path.is_symlink() and path.resolve().is_relative_to(root),
                'Unexpected non-file or link in the release checkout.')
        require(secret not in path.read_bytes(), 'Downloaded client secret appears in a tracked source file.')
    spec = importlib.util.spec_from_file_location('release_gate', root / 'tool/check_release_pull_request.py')
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    try:
        code = module.validate_versions(lambda p: (root / p).read_text(), version)
    except (ValueError, ET.ParseError, OSError):
        raise ReleaseError('Release metadata does not match the requested version.') from None
    require(code >= minimum_code, 'Android version code is too old.')
    check_recipe(root / 'snap/snapcraft.yaml', version)


class RecipeLoader(yaml.SafeLoader):
    def construct_mapping(self, node, deep=False):
        result = super().construct_mapping(node, deep)
        require(len(result) == len(node.value), 'Duplicate Snap metadata field.')
        return result


def check_recipe(path, version):
    recipe = yaml.load(path.read_text(), Loader=RecipeLoader)
    require(isinstance(recipe, dict) and all(recipe.get(field) == value for field, value in
            {'name': 'busymax', 'version': f'v{version}', 'base': 'core24',
             'grade': 'devel', 'confinement': 'strict'}.items()), 'Snap metadata is inconsistent.')
    require(isinstance(recipe.get('apps'), dict) and set(recipe['apps']) == {'busymax'},
            'Unexpected Snap application.')
    app = recipe['apps']['busymax']
    require(isinstance(app, dict) and app.get('command') == 'bin/busymax-launch' and
            app.get('autostart') == 'io.busystack.busymax-autostart.desktop',
            'Snap launcher or autostart configuration is inconsistent.')
    return recipe


def tool_gate(source, flutter, *, execute=None):
    execute = execute or run
    flutter = flutter.resolve()
    dart = flutter.parent / 'cache/dart-sdk/bin/dart'
    require(flutter.name == 'flutter' and flutter.is_file() and dart.is_file(),
            'Flutter and its bundled Dart executable are required.')
    execute(['python3', 'tool/verify_upstream_packages.py', '--sdk-only', '--sdk', flutter.parent.parent,
             '--require-target', 'linux-debug', '--require-target', 'linux-release'], source,
            label='Checking the installed SDK before execution')
    execute([dart, source / 'tool/verify_flutter_sdk.dart', '--flutter', flutter, '--dart', dart,
             '--expected-flutter', FLUTTER_VERSION, '--expected-dart', DART_VERSION], source)
    require(execute(['snapcraft', 'version'], source) == f'snapcraft {SNAPCRAFT_VERSION}',
            'Snapcraft version does not match the reviewed release toolchain.')
    for tool in ('git', 'cmake', 'ctest', 'clang++', 'g++', 'ninja', 'pkg-config', 'xvfb-run',
                 'dbus-run-session', 'glib-compile-schemas', 'unsquashfs', 'lxc'):
        require(shutil.which(tool) is not None, f'Required release tool is missing: {tool}.')
    return dart


def private_name(path):
    return re.fullmatch(r'(?:client_secret.*|busymax-oauth.*|release\.local|busymax-dart-defines)\.json',
                        path.name, re.I) is not None


def regular(root, relative):
    path = root / relative
    return path.is_file() and path.resolve() == path and path.stat().st_size > 0


def workspace_gate(workspace, source):
    require(not workspace.exists() and not workspace.is_symlink(),
            'Release workspace already exists. Choose a new workspace; existing contents are never removed.')
    require(not source.resolve().is_relative_to(workspace.resolve()), 'Workspace cannot contain the source checkout.')
    workspace.mkdir(mode=0o700, parents=True, exist_ok=False)
    (workspace / '.busymax-release-workspace').write_text('schema=1\n')
    os.chmod(workspace / '.busymax-release-workspace', 0o600)


def bundle_gate(bundle, configuration, version=None):
    required = ['busymax', 'lib/libapp.so', 'lib/libflutter_linux_gtk.so',
                'data/icudtl.dat', 'data/flutter_assets/docs/google_setup.md',
                'data/flutter_assets/docs/microsoft_setup.md',
                'data/flutter_assets/assets/branding/busymax-logo.svg']
    require(all(regular(bundle, p) for p in required), 'Release bundle or a required asset is missing.')
    require(os.access(bundle / 'busymax', os.X_OK), 'Release launcher is not executable.')
    if version is not None:
        require(regular(bundle, 'data/flutter_assets/version.json'), 'Missing Flutter version metadata.')
        metadata = read_object(bundle / 'data/flutter_assets/version.json')
        require(metadata.get('version') == version and metadata.get('app_name') == 'busymax',
                'Compiled Flutter bundle has a stale or unintended application version.')
    binary = (bundle / 'lib/libapp.so').read_bytes()
    for value in configuration.values():
        require(value.encode() in binary or value.encode('utf-16le') in binary,
                'The intended OAuth/application metadata is absent from the compiled application.')
    require(not any(private_name(path) for path in bundle.rglob('*')),
            'Downloaded/generated credential files reached the bundle.')


def package_gate(artifact, output, version, configuration, source, *, execute=None):
    execute = execute or run
    require(artifact.parent == output and regular(output, artifact.name), 'Snapcraft did not produce the final Snap.')
    require(list(output.glob('*.snap')) == [artifact], 'Unexpected package artifacts were produced.')
    unpacked = output / 'inspection'
    execute(['unsquashfs', '-no-progress', '-d', unpacked, artifact], source, capture=False)
    require(regular(unpacked, 'meta/snap.yaml'), 'Missing Snap metadata.')
    recipe = check_recipe(unpacked / 'meta/snap.yaml', version)
    require(recipe.get('architectures') == ['amd64'], 'Unexpected Snap architecture.')
    wrapper = unpacked / 'bin/busymax-launch'
    require(regular(unpacked, 'bin/busymax-launch') and os.access(wrapper, os.X_OK), 'Packaged launcher is missing or is not executable.')
    require(wrapper.read_bytes() == (source / 'snap/local/busymax-launch').read_bytes(),
            'Packaged launcher differs from source.')
    for asset in ['share/applications/io.busystack.busymax.desktop',
                  'share/metainfo/io.busystack.busymax.metainfo.xml',
                  'share/icons/hicolor/scalable/apps/io.busystack.busymax.svg']:
        require(regular(unpacked, asset), 'A required packaged launcher or asset is missing.')
    latest = ET.parse(unpacked / 'share/metainfo/io.busystack.busymax.metainfo.xml').find('releases/release')
    require(latest is not None and latest.get('version') == f'v{version}', 'Packaged AppStream version is inconsistent.')
    launchers = list((unpacked / 'meta/gui').glob('*.desktop'))
    require([p.name for p in launchers] == ['busymax.desktop'] and regular(unpacked, 'meta/gui/busymax.desktop'), 'Packaged desktop launchers are inconsistent.')
    bundle_gate(unpacked, configuration, version)
    require(not os.path.lexists(unpacked / 'lib/libdartjni.so'), 'Unused Linux JNI bridge was packaged.')
    return unpacked


def sha256(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream, 'sha256').hexdigest()


def build_environment(workspace, flutter):
    for name in ('tmp', 'pub-cache', 'home'):
        (workspace / name).mkdir(mode=0o700)
    temporary = str(workspace / 'tmp')
    return {
        'HOME': str(workspace / 'home'),
        'PATH': f'{flutter.parent}:/usr/bin:/bin:/snap/bin',
        'LANG': 'C.UTF-8', 'LC_ALL': 'C.UTF-8', 'TZ': 'UTC',
        'TMPDIR': temporary, 'TMP': temporary, 'TEMP': temporary,
        'PUB_CACHE': str(workspace / 'pub-cache'), 'PUB_HOSTED_URL': 'https://pub.dev',
        'FLUTTER_ROOT': str(flutter.parent.parent), 'FLUTTER_SUPPRESS_ANALYTICS': 'true',
        'DART_SUPPRESS_ANALYTICS': 'true', 'GIT_TERMINAL_PROMPT': '0',
        'PYTHONNOUSERSITE': '1', 'PYTHONDONTWRITEBYTECODE': '1',
    }


def build(options):
    require(platform.system() == 'Linux' and platform.machine() in ('x86_64', 'amd64'),
            'Official local Snap builds require Linux amd64.')
    source = options.source.resolve()
    workspace = options.workspace.absolute()
    workspace_gate(workspace, source)
    workspace = workspace.resolve()
    log = workspace / 'build.log'
    log.touch(mode=0o600, exist_ok=False)
    started = time.monotonic()
    try:
        return qualify(options, source, workspace, log)
    except BaseException as error:
        with ignore_interrupts():
            (workspace / 'artifacts/manifest.json').unlink(missing_ok=True)
            reason = str(error) if isinstance(error, ReleaseError) else type(error).__name__
            with log.open('a') as stream:
                stream.write(f'\n[release] Failed after {time.monotonic()-started:.1f}s: {reason}\n')
        raise


def qualify(options, source, workspace, log):
    configuration = google_configuration(options.google_oauth, source)
    configuration.update(public_configuration(options.local_config))
    redactions = tuple(configuration.values()) + tuple(f'{key}={value}' for key, value in configuration.items())
    root = workspace / 'busymax'
    flutter = options.flutter.resolve()
    build_env = build_environment(workspace, flutter)
    # Only Git transport and the host Snap/LXD clients need user settings.
    host_env = {**build_env, **{k: os.environ[k] for k in ('HOME', 'USER', 'LOGNAME',
                'SSH_AUTH_SOCK', 'XDG_RUNTIME_DIR') if k in os.environ}}

    def execute(arguments, cwd, **kwargs):
        host = (arguments[:2] == ['git', 'fetch'] or arguments[0] == 'snapcraft'
                or 'tool/release/verify_snap_runtime.sh' in arguments)
        return run(arguments, cwd, log=log, redactions=redactions, env=host_env if host else build_env,
                   idle_timeout=options.idle_timeout, step_timeout=options.step_timeout,
                   grace=options.grace, **kwargs)

    def step(arguments, label, *, capture=False):
        return execute(arguments, root, label=label, capture=capture)

    def clean_checkout(label):
        require(not step(['git', 'status', '--porcelain', '--untracked-files=all'], label, capture=True)
                and not os.path.lexists(root / 'pubspec_overrides.yaml'),
                'Source, generated files or dependency locks changed in the release checkout.')

    minimum_code = source_gate(source, options.revision, options.version, execute=execute)
    execute(['git', 'clone', '--no-hardlinks', '--no-checkout', source, root], workspace)
    step(['git', 'checkout', '--detach', options.revision], 'Checking out the exact source revision')
    require(step(['git', 'rev-parse', 'HEAD'], 'Confirming release revision', capture=True) == options.revision,
            'Isolated checkout does not match the requested revision.')
    require(not os.path.lexists(root / 'build'), 'A stale Flutter bundle reached the isolated source checkout.')
    checkout_gate(root, options.version, configuration['BUSYMAX_GOOGLE_OAUTH_CLIENT_SECRET'].encode(),
                  minimum_code, execute)
    dart = tool_gate(root, flutter, execute=execute)
    integrity = ['python3', 'tool/verify_upstream_packages.py', '--sdk', flutter.parent.parent,
                 '--require-target', 'linux-debug', '--require-target', 'linux-release']
    # Flutter's locked restore runs GenerateLocalizationsTarget for generate: true.
    step([flutter, 'pub', 'get', '--enforce-lockfile'], 'Resolving locked dependencies and generating localization')
    step(integrity, 'Verifying official SDK and resolved dependencies')
    verify_shared = ['python3', 'tool/verify_shared_dependencies.py']
    dependencies = json.loads(step(verify_shared, 'Verifying resolved shared Git releases', capture=True))
    require(isinstance(dependencies, dict) and set(dependencies) == {'busystack_dav', 'busystack_graph', 'busystack_contacts'},
            'Incomplete shared dependency evidence.')
    step([dart, 'run', 'build_runner', 'build', '--force-jit'], 'Generating Drift sources')
    clean_checkout('Verifying generated-source and lockfile consistency')
    step([dart, 'format', '--output=none', '--set-exit-if-changed', '.'], 'Checking source formatting')
    step([flutter, 'analyze', '--no-pub'], 'Analyzing source')
    step([dart, 'run', 'tool/check_platform_boundaries.dart'], 'Checking platform boundaries')
    # Flutter 3.50 copies a kernel per suite before completing the compilation
    # request. ENOSPC here leaves the queue waiting, even after workers exit.
    scratch = Path(build_env['TMPDIR'])
    minimum = options.min_test_space_mib or 192 * (options.test_jobs + 2)
    available = shutil.disk_usage(scratch).free >> 20
    require(available >= minimum,
            f'Insufficient Flutter test scratch space: {available} MiB available, {minimum} MiB required.')
    step([flutter, 'test', '--no-pub', '--reporter', 'expanded', '--concurrency', str(options.test_jobs)],
         'Running Flutter regression tests')
    step(['python3', '-m', 'unittest', 'discover', '-s', 'test/tool', '-p', '*_test.py'], 'Running tool regression tests')
    step(['python3', '-m', 'unittest', 'discover', '-s', 'tool', '-p', 'test_upstream_packages.py'],
         'Testing upstream integrity checks')
    step(['bash', 'tool/release/check_linux_native.sh'], 'Running native Linux checks')
    step(['env', f'XDG_CONFIG_HOME={root / "build/linux/native-tests/gtk-config"}',
          'xvfb-run', '-a', 'dbus-run-session', '--',
          flutter, 'test', '--no-pub', 'integration_test/gtk_header_icons_integration_test.dart', '-d', 'linux'],
         'Verifying Flutter native GTK header integration')
    reader = 'build/linux/registration-reader-tests'
    step(['cmake', '-S', 'native/registration_reader', '-B', reader], 'Configuring native registration checks')
    step(['cmake', '--build', reader, '--target', 'busymax_registration_reader_tests'], 'Building native registration checks')
    step(['ctest', '--test-dir', reader, '--no-tests=error', '--output-on-failure'], 'Testing native registration handling')
    bundle = root / 'build/linux/x64/release/bundle'
    require(not os.path.lexists(bundle), 'Unexpected stale release bundle exists before compilation.')
    with tempfile.TemporaryDirectory(prefix='.oauth-', dir=workspace) as temporary:
        defines = Path(temporary) / 'busymax-oauth.json'
        with defines.open('x', encoding='utf-8') as stream:
            os.chmod(defines, 0o600)
            json.dump(configuration, stream)
        step([dart, 'run', 'tool/check_desktop_oauth_config.dart', '--config', defines], 'Validating production configuration')
        try:
            step([flutter, 'build', 'linux', '--no-pub', '--release', '-t', 'lib/main_linux.dart',
                  f'--dart-define-from-file={defines}'], 'Compiling configured Linux application')
        finally:
            # Both generated command files embed the entire Base64 DART_DEFINES.
            # Neither is needed by the dump recipe or any post-build check.
            with ignore_interrupts():
                (root / 'linux/flutter/ephemeral/generated_config.cmake').unlink(missing_ok=True)
                (bundle.parent / 'build.ninja').unlink(missing_ok=True)
    step(integrity, 'Verifying official SDK and dependencies after compilation')
    require(json.loads(step(verify_shared, 'Rechecking shared Git releases after compilation', capture=True)) == dependencies,
            'Resolved shared Git revisions changed during compilation.')
    bundle_gate(bundle, configuration, options.version)
    clean_checkout('Verifying source and dependency locks after compilation')
    output = workspace / 'artifacts'
    output.mkdir(mode=0o700)
    artifact = output / f'busymax_v{options.version}_amd64.snap'
    # Keep generated CMake defines, the debug bundle, Git history and test data
    # outside Snapcraft's project mount. The dump recipe only needs these inputs.
    project = workspace / 'pack'
    for relative in ('snap/snapcraft.yaml', 'snap/local/busymax-launch',
                     'assets/branding/busymax-logo.svg', 'linux/io.busystack.busymax.desktop',
                     'linux/io.busystack.busymax.metainfo.xml', bundle.relative_to(root)):
        src, dest = root / relative, project / relative
        dest.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
        if src.is_dir():
            shutil.copytree(src, dest, symlinks=True)
        else:
            shutil.copy2(src, dest)
    pack_output = project / 'build/snap-output'
    pack_output.mkdir(mode=0o700)
    execute(['snapcraft', 'pack', '--use-lxd', '--output', 'build/snap-output'], project,
            label='Packaging the canonical Snap in isolated Ubuntu 24.04 LXD', capture=False)
    packed = pack_output / artifact.name
    require(regular(pack_output, artifact.name), 'Snapcraft did not produce the final Snap.')
    require(list(pack_output.iterdir()) == [packed], 'Unexpected package artifacts were produced.')
    packed.rename(artifact)
    digest = sha256(artifact)
    package_gate(artifact, output, options.version, configuration, root, execute=execute)
    step(['bash', 'tool/release/verify_snap_runtime.sh', artifact, output / 'runtime.json'], 'Verifying a fresh isolated strict Snap installation')
    runtime = read_object(output / 'runtime.json')
    require(set(runtime) == {'schema', 'environment', 'startup_x11', 'startup_wayland', 'restart',
                             'confined_network', 'snap_sha256', 'elf_dependencies', 'interactive_provider_acceptance'}
            and runtime.get('interactive_provider_acceptance') == 'pending' and runtime.get('schema') == 1 and runtime.get('environment') == 'fresh Ubuntu 24.04 LXD VM' and
            runtime.get('startup_x11') is True and runtime.get('startup_wayland') is True and
            runtime.get('restart') is True and runtime.get('confined_network') is True and
            runtime.get('snap_sha256') == digest == sha256(artifact) and runtime.get('elf_dependencies') is True,
            'Fresh installation runtime checks did not pass.')
    (output / f'{artifact.name}.sha256').write_text(f'{digest}  {artifact.name}\n')
    manifest = {'schema': 1, 'status': 'candidate', 'release_ready': False,
                'version': options.version, 'revision': options.revision,
                'sha256': digest, 'artifact': str(artifact), 'flutter': FLUTTER_VERSION, 'dart': DART_VERSION,
                'pubspec_lock_sha256': sha256(root / 'pubspec.lock'), 'test_jobs': options.test_jobs,
                'snapcraft': SNAPCRAFT_VERSION, 'base': 'core24', 'grade': 'devel', 'confinement': 'strict',
                'dependencies': dependencies,
                'google_registration': 'busymaxManaged',
                'google_client_id_sha256': hashlib.sha256(configuration['BUSYMAX_GOOGLE_OAUTH_CLIENT_ID'].encode()).hexdigest(),
                'google_project_id': configuration['BUSYMAX_GOOGLE_OAUTH_PROJECT_ID'], 'managed_microsoft': 'BUSYMAX_MICROSOFT_OAUTH_CLIENT_ID' in configuration,
                'runtime': runtime, 'remaining_acceptance': [
                    'Google Console APIs, audience, publishing, branding and verification review',
                    'Real Google Calendar/Tasks/optional read-only contacts authorization, same-account recovery and restart',
                    'Provider upgrade/session recovery and Microsoft/Nextcloud/iCloud round trips',
                    'Desktop tray, file pickers, browser callback, notifications and secret-storage interaction review']}
    # Never emit a success manifest before every automated step passes.
    pending = output / '.manifest.tmp'
    with pending.open('x') as stream:
        json.dump(manifest, stream, indent=2)
        stream.write('\n')
    pending.rename(output / 'manifest.json')
    print(f'Candidate built. Remaining acceptance is recorded in {output / "manifest.json"}.', flush=True)
    print(artifact, flush=True)
    return artifact


def positive(value):
    result = int(value)
    if result <= 0:
        raise argparse.ArgumentTypeError('Expected a positive integer.')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--source', type=Path, default=Path(__file__).resolve().parents[2])
    parser.add_argument('--revision', required=True)
    parser.add_argument('--version', required=True)
    parser.add_argument('--workspace', type=Path, required=True)
    parser.add_argument('--google-oauth', type=Path, required=True, help='External Desktop JSON file or a directory containing exactly one JSON')
    parser.add_argument('--local-config', type=Path, help='Ignored local Microsoft public settings JSON')
    parser.add_argument('--flutter', type=Path, default=Path.home() / 'flutter-sdk/bin/flutter')
    parser.add_argument('--test-jobs', type=positive, default=4, help='Concurrent Flutter test suites (default 4)')
    parser.add_argument('--min-test-space-mib', type=positive,
                        help='Free workspace MiB required for test kernels (default 192 per suite plus two copies)')
    parser.add_argument('--idle-timeout', type=positive, default=600, help='Maximum seconds without child output')
    parser.add_argument('--step-timeout', type=positive, default=3600, help='Maximum seconds per command')
    parser.add_argument('--grace', type=positive, default=5, help='Seconds for descendant shutdown and pipe draining')
    try:
        with release_signals():
            build(parser.parse_args())
    except (KeyboardInterrupt, ReleaseInterrupted) as error:
        print('Release interrupted; owned subprocesses were stopped. Workspace retained.', file=sys.stderr)
        return 128 + (error.signum if isinstance(error, ReleaseInterrupted) else signal.SIGINT)
    except (ReleaseError, OSError, ValueError, ET.ParseError, yaml.YAMLError) as error:
        # OS failures can include filenames; no configuration contents are emitted.
        print(str(error) if isinstance(error, ReleaseError) else 'A required release file/tool could not be accessed.', file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main())
