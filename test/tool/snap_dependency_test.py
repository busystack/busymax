"""Verify the package identities used by local Snap qualification."""
import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

import yaml

ROOT = Path(__file__).resolve().parents[2]
with patch.object(sys, 'path', [str(ROOT / 'tool'), *sys.path]):
    import verify_shared_dependencies as dependencies


class SnapDependencyTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name).resolve()
        self.app = self.root / 'app'
        self.cache = self.root / 'cache'
        self.sdk = self.root / 'sdk'
        self.config = self.app / '.dart_tool/package_config.json'
        self.config.parent.mkdir(parents=True)
        self.lock = self.app / 'pubspec.lock'
        self.packages = [{'name': 'busymax', 'rootUri': '../'}]

    def verify(self):
        self.config.write_text(json.dumps({'packages': self.packages}))
        dependencies.verify_roots(self.app, self.cache, self.sdk)

    def test_hosted_checksums_roots_and_full_inventory(self):
        self.lock.write_text(yaml.safe_dump({'packages': {'example': {
            'source': 'hosted', 'version': '1.2.3', 'description': {
                'name': 'example', 'url': 'https://pub.dev', 'sha256': 'a' * 64}}}}))
        package = self.cache / 'hosted/pub.dev/example-1.2.3'
        package.mkdir(parents=True)
        checksum = self.cache / 'hosted-hashes/pub.dev/example-1.2.3.sha256'
        checksum.parent.mkdir(parents=True)
        checksum.write_text('a' * 64)
        with self.assertRaisesRegex(ValueError, 'inventory'):
            self.verify()
        self.packages.append({'name': 'example', 'rootUri': package.as_uri()})
        self.verify()
        checksum.write_text('b' * 64)
        with self.assertRaisesRegex(ValueError, 'identity'):
            self.verify()
        checksum.write_text('a' * 64)
        self.packages[-1]['rootUri'] = self.app.as_uri()
        with self.assertRaisesRegex(ValueError, 'root'):
            self.verify()

    def test_git_requires_the_locked_release_tag_and_expected_mirror(self):
        self.lock.write_bytes((ROOT / 'pubspec.lock').read_bytes())
        locks = dependencies.shared_locks(self.app)
        for name in locks:
            checkout = self.cache / 'git' / name
            (checkout / '.git').mkdir(parents=True)
            self.packages.append({'name': name, 'rootUri': checkout.as_uri()})
        self.config.write_text(json.dumps({'packages': self.packages}))

        def git(root, *args, **kwargs):
            record = locks[root.name]
            if args[0] == 'status':
                return b''
            if args[0] == 'remote':
                if root.parent.name == 'cache':
                    return record['url']
                return str(self.cache / 'git/cache' / root.name)
            if args[1] == '--verify':
                self.assertEqual(args[2], f"refs/tags/v{record['version']}^{{commit}}")
                return 'f' * 40 if wrong_tag else record['revision']
            return record['revision']

        with patch.object(dependencies, 'git', side_effect=git):
            wrong_tag = False
            self.assertEqual(set(dependencies.resolved_shared(self.app, self.cache)), set(locks))
            wrong_tag = True
            with self.assertRaisesRegex(ValueError, 'release tag'):
                dependencies.resolved_shared(self.app, self.cache)
