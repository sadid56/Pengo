"""Download a pinned public dependency without replacing a valid cache on failure."""
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
from urllib.parse import urlsplit


def sources(url):
    yield url
    parsed = urlsplit(url)
    if parsed.hostname in {'packages.termux.dev', 'packages-cf.termux.dev'}:
        for host in ('termux.librehat.com', 'mirrors.tuna.tsinghua.edu.cn/termux'):
            yield f'https://{host}{parsed.path}'


def fetch(url, digest, destination):
    if destination.is_file() and hashlib.sha256(destination.read_bytes()).hexdigest() == digest:
        return
    with tempfile.TemporaryDirectory(dir=destination.parent) as tmp:
        candidate = Path(tmp) / 'archive'
        for source in sources(url):
            result = subprocess.run([
                'curl', '--proto', '=https', '--proto-redir', '=https',
                '--connect-timeout', '10', '--max-time', '180', '--retry', '2',
                '-fsSL', source, '-o', candidate,
            ])
            if result.returncode == 0 and candidate.is_file() and hashlib.sha256(candidate.read_bytes()).hexdigest() == digest:
                candidate.replace(destination)
                return
    raise RuntimeError(f'No verified archive available for {destination.name}')


if __name__ == '__main__':
    fetch(sys.argv[1], sys.argv[2], Path(sys.argv[3]))
