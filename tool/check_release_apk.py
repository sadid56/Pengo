"""Check the final APK's native ABI and 16 KiB ELF load segment alignment."""
import struct
import sys
from zipfile import ZipFile

required = {'libapp.so', 'libflutter.so', 'libproot.so', 'libXlorie.so',
            'libwldroid-compositor.so', 'liblm_foot.so', 'liblm_bash.so', 'libbusybox.so'}
seen = set()
with ZipFile(sys.argv[1]) as apk:
    for name in apk.namelist():
        if not name.startswith('lib/') or not name.endswith('.so'):
            continue
        if not name.startswith('lib/arm64-v8a/'):
            sys.exit(f'Unexpected ABI: {name}')
        binary = apk.read(name)
        if binary[:6] != b'\x7fELF\x02\x01' or struct.unpack_from('<H', binary, 18)[0] != 183:
            sys.exit(f'Not a 64-bit ARM ELF: {name}')
        table = struct.unpack_from('<Q', binary, 32)[0]
        stride, count = struct.unpack_from('<HH', binary, 54)
        loads = [struct.unpack_from('<IIQQQQQQ', binary, table + i * stride) for i in range(count)]
        loads = [h for h in loads if h[0] == 1]
        if not loads or any(h[7] < 16384 or (h[2] - h[3]) % 16384 for h in loads):
            sys.exit(f'Invalid 16 KiB segment alignment: {name}')
        seen.add(name.rsplit('/', 1)[1])
if required - seen:
    sys.exit(f'Missing native libraries: {sorted(required - seen)}')
print(f'Checked {len(seen)} ARM64 libraries for 16 KiB ELF alignment.')
