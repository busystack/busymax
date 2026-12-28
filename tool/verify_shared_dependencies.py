#!/usr/bin/env python3
"""Verify the Git checkouts selected by Pub against the generated lockfile."""

import json
import os
from pathlib import Path
import re
import subprocess

import yaml

from verify_upstream_packages import package_root

SHARED = ('busystack_dav', 'busystack_graph', 'busystack_contacts')


def shared_locks(app):
    # Pub writes one two-space mapping per package. Read only the scalar fields
    # of the Git entries this application is expected to resolve.
    lock = (app / 'pubspec.lock').read_text()
    records = {}
    for name in SHARED:
        blocks = re.findall(rf'^  {name}:\n((?:    [^\n]*\n)+)', lock, re.M)
        if len(blocks) != 1:
            raise ValueError(f'Missing or duplicate lock entry for {name}')
        fields = {}
        for line in blocks[0].splitlines():
            key, _, value = line.strip().partition(':')
            if key in fields:
                raise ValueError(f'Duplicate lock field for {name}: {key}')
            fields[key] = value.strip().strip('"')
        url = f'https://github.com/busystack/{name}.git'
        revision = fields.get('resolved-ref', '')
        version = fields.get('version', '')
        expected = {'source': 'git', 'path': '.', 'tag-pattern': 'v{{version}}', 'url': url}
        if (any(fields.get(key) != value for key, value in expected.items())
                or 'ref' in fields or not re.fullmatch(r'[0-9a-f]{40}', revision)
                or not re.fullmatch(r'\d+\.\d+\.\d+', version)):
            raise ValueError(f'Invalid Git lock entry for {name}')
        records[name] = {'url': url, 'version': version, 'revision': revision}
    return records


def git(root, *args, **kwargs):
    env = {key: value for key, value in os.environ.items() if not key.startswith('GIT_')}
    return subprocess.check_output(
        ['git', '--no-optional-locks', '-c', 'core.fsmonitor=false',
         '-c', f'core.hooksPath={os.devnull}', '-C', str(root), *args],
        env=env, timeout=60, **kwargs,
    )


def verify_roots(app, cache, sdk):
    """Bind every package in the generated configuration to its locked source."""
    configuration = app / '.dart_tool/package_config.json'
    packages = json.loads(configuration.read_text())['packages']
    locked = yaml.safe_load((app / 'pubspec.lock').read_text())['packages']
    roots = {item['name']: package_root(configuration, item['rootUri']) for item in packages}
    if (len(roots) != len(packages) or set(roots) != set(locked) | {'busymax'}
            or roots['busymax'] != app):
        raise ValueError('Resolved package inventory differs from pubspec.lock')
    for name, entry in locked.items():
        source = entry['source']
        description = entry['description']
        if source == 'hosted':
            directory = f"{name}-{entry['version']}"
            expected = cache / 'hosted/pub.dev' / directory
            checksum = cache / 'hosted-hashes/pub.dev' / f'{directory}.sha256'
            if (description['url'] != 'https://pub.dev' or description['name'] != name
                    or checksum.resolve() != checksum or checksum.read_text().strip() != description['sha256']):
                raise ValueError(f'{name} hosted identity differs from pubspec.lock')
        elif source == 'sdk' and description == 'flutter':
            expected = sdk / ('bin/cache/pkg' if name == 'sky_engine' else 'packages') / name
        elif source == 'git' and name in SHARED:
            continue  # Checked against the commit, upstream and tag below.
        elif source == 'path' and name == 'busymax_android_platform':
            expected = app / 'packages/busymax_android_platform'
        else:
            raise ValueError(f'Unreviewed package source for {name}')
        if roots[name] != expected or not expected.is_dir():
            raise ValueError(f'Unexpected resolved package root for {name}')


def resolved_shared(app, cache):
    configuration = app / '.dart_tool/package_config.json'
    packages = json.loads(configuration.read_text())['packages']
    records = shared_locks(app)
    for name, record in records.items():
        roots = [package_root(configuration, item['rootUri'])
                 for item in packages if item['name'] == name]
        if len(roots) != 1:
            raise ValueError(f'Missing or duplicate package configuration entry for {name}')
        root = roots[0]
        if (root.parent != cache.resolve() / 'git' or (root / '.git').is_symlink()
                or not (root / '.git').is_dir()):
            raise ValueError(f'{name} is not a resolved Pub Git checkout')
        mirror = Path(git(root, 'remote', 'get-url', 'origin', text=True).strip()).resolve()
        if (mirror.parent != cache.resolve() / 'git/cache' or
                git(mirror, 'remote', 'get-url', 'origin', text=True).strip() != record['url']):
            raise ValueError(f'{name} was not resolved from its released repository')
        revision = git(root, 'rev-parse', 'HEAD', text=True).strip()
        if revision != record['revision']:
            raise ValueError(f'{name} resolved Git commit differs from pubspec.lock')
        tag = f"refs/tags/v{record['version']}^{{commit}}"
        if git(root, 'rev-parse', '--verify', tag, text=True).strip() != revision:
            raise ValueError(f'{name} release tag differs from pubspec.lock')
        if git(root, 'status', '--porcelain', '--untracked-files=all', '--ignored=matching'):
            raise ValueError(f'{name} resolved Git checkout contains local changes')
        record['root'] = root
    return records


if __name__ == '__main__':
    app = Path(__file__).resolve().parents[1]
    cache = Path(os.environ['PUB_CACHE']).resolve()
    verify_roots(app, cache, Path(os.environ['FLUTTER_ROOT']).resolve())
    records = resolved_shared(app, cache)
    for record in records.values():
        del record['root']
    print(json.dumps(records))
