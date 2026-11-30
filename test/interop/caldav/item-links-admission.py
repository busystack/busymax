#!/usr/bin/env python3
"""Compare independent CalDAV GET readback after conditional item-link writes."""

import argparse
import base64
from collections import Counter
import hashlib
import importlib.util
import json
from pathlib import Path
import re
from uuid import uuid4

COMPONENTS = ('VEVENT', 'VTODO', 'VJOURNAL')
URL = 'URL:https://example.test/project'
URI = 'ATTACH:https://example.test/report.pdf'
URI2 = 'ATTACH;VALUE=URI;FMTTYPE=text/plain:https://example.test/notes.txt'
DUPLICATE = 'ATTACH;X-LABEL=reference:https://example.test/report.pdf'
FILE = 'ATTACH;FMTTYPE=text/plain;ENCODING=BASE64;VALUE=BINARY;X-FILENAME=hello.txt:SGVsbG8='
FILE2 = 'ATTACH;FMTTYPE=application/octet-stream;VALUE=BINARY;ENCODING=BASE64;FILENAME=blank.bin:'
UNICODE = 'ATTACH;VALUE=BINARY;ENCODING=BASE64;X-FILENAME="résumé,^\'final^\'.txt":w6k='
ALTERNATE = 'ATTACH;VALUE=BINARY;ENCODING=BASE64;X-FILENAME=hello.txt:AAEC/w=='
CRLF = b'\r\n'


def load_probe(server):
    path = server / 'qualification/clients/journal-admission.py'
    spec = importlib.util.spec_from_file_location('journal_admission', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def fold(line):
    lines = []
    chunk = bytearray()
    for character in line:
        encoded = character.encode()
        if len(chunk) + len(encoded) > 75:
            lines.append(bytes(chunk))
            chunk = bytearray(b' ')
        chunk.extend(encoded)
    return CRLF.join([*lines, bytes(chunk)])


def resource(component, uid, properties, *, detached=None, summary='Attachment fixture'):
    lines = [
        'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//BusyMax//Item link QA//EN',
        f'BEGIN:{component}', f'UID:{uid}', 'DTSTAMP:20261129T100000Z',
        'DTSTART:20261129T120000Z',
    ]
    if component == 'VEVENT':
        lines.append('DTEND:20261129T130000Z')
    if detached is not None:
        lines.append('RRULE:FREQ=DAILY;COUNT=3')
    lines.extend([f'SUMMARY:{summary}', *properties, f'END:{component}'])
    if detached is not None:
        lines.extend([
            f'BEGIN:{component}', f'UID:{uid}', 'DTSTAMP:20261129T100000Z',
            'RECURRENCE-ID:20261130T120000Z', 'DTSTART:20261130T140000Z',
            'SUMMARY:Detached attachment fixture', *detached, f'END:{component}',
        ])
    lines.append('END:VCALENDAR')
    return CRLF.join(map(fold, lines)) + CRLF


def binary_hashes(body):
    unfolded = re.sub(rb'\r?\n[ \t]', b'', body)
    return sorted(
        hashlib.sha256(base64.b64decode(line.split(b':', 1)[1], validate=True)).hexdigest()
        for line in unfolded.splitlines()
        if line.startswith(b'ATTACH;') and b'VALUE=BINARY' in line.split(b':', 1)[0]
    )


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--server', required=True, type=Path)
    ap.add_argument('--profile', required=True, type=Path)
    ap.add_argument('--provider', required=True, choices=['caldav', 'nextcloud'])
    ap.add_argument('--evidence', required=True, type=Path)
    args = ap.parse_args()
    probe = load_probe(args.server)
    profile = json.loads(args.profile.read_text())[args.provider]
    endpoint = profile['authority'].rstrip('/') + (
        '/dav/' if args.provider == 'caldav' else '/remote.php/dav/'
    )
    dav = probe.Dav(endpoint, profile['username'], profile['password'], profile['caFile'])
    principal, = dav.properties(endpoint, '<d:current-user-principal/>').values()
    principal_href = principal[probe.D + 'current-user-principal'].findtext(probe.D + 'href')
    home, = dav.properties(principal_href, '<c:calendar-home-set/>').values()
    home_href = home[probe.C + 'calendar-home-set'].findtext(probe.D + 'href').rstrip('/')
    args.evidence.mkdir(parents=True, exist_ok=True)
    cases = Counter()
    members = []
    for component in COMPONENTS:
        collection = f'{home_href}/busymax-item-links-{uuid4().hex}/'
        body = (
            '<c:mkcalendar xmlns:d="DAV:" xmlns:c="urn:ietf:params:xml:ns:caldav">'
            '<d:set><d:prop><d:displayname>BusyMax item links fixture</d:displayname>'
            f'<c:supported-calendar-component-set><c:comp name="{component}"/>'
            '</c:supported-calendar-component-set></d:prop></d:set></c:mkcalendar>'
        )
        status, _, _ = dav.request('MKCALENDAR', collection, body, probe.XML)
        if status != 201:
            raise RuntimeError(f'{component} MKCALENDAR returned HTTP {status}')

        def verify(case, href, expected, before=None):
            condition = {'If-None-Match': '*'} if before is None else {'If-Match': before[1]['ETag']}
            put, _, response = dav.request('PUT', href, expected, {**probe.ICAL, **condition})
            observed = dav.request('GET', href)
            expected_hashes = binary_hashes(expected)
            actual_hashes = binary_hashes(observed[2]) if observed[0] == 200 else []
            success = (
                put in {200, 201, 204} and observed[0] == 200 and observed[1].get('ETag')
                and probe.semantic_lines(expected) == probe.semantic_lines(observed[2])
                and expected_hashes == actual_hashes
            )
            prior_unchanged = (
                observed[0] == 404 if before is None
                else observed[2] == before[2] and observed[1].get('ETag') == before[1].get('ETag')
            )
            name = f'{component.lower()}-{case}'
            (args.evidence / f'{name}.ics').write_bytes(expected)
            if observed[0] == 200:
                (args.evidence / f'{name}.readback.ics').write_bytes(observed[2])
            row = dict(
                component=component, case=case, method='PUT', condition=next(iter(condition)),
                put=put, get=observed[0], exactInventory=bool(success),
                expectedBinarySha256=expected_hashes, actualBinarySha256=actual_hashes,
                davErrors=probe.error_names(response),
                responseSha256=hashlib.sha256(response).hexdigest(),
                priorUnchangedOnRejection=prior_unchanged if put >= 400 else None,
            )
            print(json.dumps(row), flush=True)
            cases[bool(success)] += 1
            return observed

        admissions = {
            'empty': [], 'url': [URL], 'uri': [URI], 'multiple-uri': [URI, URI2],
            'binary': [FILE], 'multiple-binary': [FILE, FILE2],
            'mixed': [URL, URI, URI2, FILE, FILE2], 'uri-parameters': [URI2],
            'binary-metadata': [FILE], 'unicode-parameters': [UNICODE],
            'duplicate-uri': [URI, DUPLICATE], 'recurring': [URL, URI, FILE],
        }
        for case, properties in admissions.items():
            uid = f'{case}-{component.lower()}'
            verify(case, collection + f'{uid}.ics', resource(
                component, uid, properties,
                detached=[URI2, FILE2] if case == 'recurring' else None,
            ))

        uid = f'replacements-{component.lower()}'
        href = collection + f'{uid}.ics'
        before = verify('replace-baseline', href, resource(component, uid, [URI, DUPLICATE, FILE]))
        mutations = [
            ('add-url', [URL, URI, DUPLICATE, FILE]),
            ('edit-url', [URL + '/new', URI, DUPLICATE, FILE]),
            ('clear-url', [URI, DUPLICATE, FILE]),
            ('add-uri', [URI, DUPLICATE, FILE, URI2]),
            ('edit-uri', [URI, DUPLICATE.replace('report.pdf', 'other.pdf'), FILE, URI2]),
            ('remove-uri', [URI, FILE, URI2]),
            ('add-binary', [URI, FILE, FILE2, URI2]),
            ('replace-binary', [URI, ALTERNATE, FILE2, URI2]),
            ('remove-binary', [URI, ALTERNATE, URI2]),
            ('unrelated-edit', [URI, ALTERNATE, URI2]),
            ('clear-attachments', []),
        ]
        for case, properties in mutations:
            before = verify(case, href, resource(
                component, uid, properties,
                summary='Changed summary' if case in {'unrelated-edit', 'clear-attachments'} else 'Attachment fixture',
            ), before)
        members.append(collection)
    print(json.dumps({'passed': cases[True], 'failed': cases[False]}))
    for collection in members:
        dav.request('DELETE', collection)
    return 1 if cases[False] else 0


if __name__ == '__main__':
    raise SystemExit(main())
