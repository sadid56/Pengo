"""Check public Pub and resolved Maven release versions against OSV."""
import json
import re
import sys
import urllib.request
from pathlib import Path


def dependencies(report):
    lock = Path('pubspec.lock').read_text()
    for name, block in re.findall(r'^  ([\w-]+):\n((?:    .*\n)+)', lock, re.M):
        if 'source: hosted' in block and 'https://pub.dev' in block:
            version = re.search(r'    version: "([^"]+)"', block)[1]
            yield 'Pub', name, version
    if 'BUILD SUCCESSFUL' not in report or ' FAILED' in report:
        raise ValueError('Expected a successful releaseRuntimeClasspath dependency report')
    for name, version, resolved in re.findall(
        r'--- ([\w.-]+:[\w.-]+):([^\s]+)(?: -> ([^\s]+))?', report
    ):
        if not name.startswith('io.flutter:'):
            yield 'Maven', name, resolved or version


def main():
    packages = sorted(set(dependencies(Path(sys.argv[1]).read_text())))
    for ecosystem in ('Pub', 'Maven'):
        count = sum(pkg[0] == ecosystem for pkg in packages)
        if not count:
            raise ValueError(f'No {ecosystem} packages resolved')
        print(f'{ecosystem}: {count}', flush=True)
    queries = [dict(package=dict(ecosystem=e, name=n), version=v) for e, n, v in packages]
    request = urllib.request.Request(
        'https://api.osv.dev/v1/querybatch', json.dumps(dict(queries=queries)).encode(),
        {'Content-Type': 'application/json'})
    with urllib.request.urlopen(request, timeout=45) as response:
        results = json.load(response)['results']
    if len(results) != len(packages):
        raise ValueError('Incomplete OSV response')
    affected = False
    for pkg, result in zip(packages, results):
        for advisory in result.get('vulns', []):
            print(*pkg, advisory['id'])
            affected = True
    if affected:
        sys.exit('Review reported advisories before release.')
    print('No matching OSV advisories for queried versions.')


if __name__ == '__main__':
    main()
