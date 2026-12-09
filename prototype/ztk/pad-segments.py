#!/usr/bin/env python3
"""pad-segments.py BINARY -- pad the segments of a ztk iOS app to whole pages.

A stopgap for ztk 1.0.0-beta.16. The aarch64-ios runtime of `ztk bundle` is
linked with segments whose sizes are not whole 16 KB pages (__TEXT ends 5,988
bytes past a page). An iPhone whose TXM checks this (our iPhone 15 Plus
does) refuses to start it: "Program specified by service is malformed",
posix_spawn error 85. The Simulator does not check, so it runs there.

This rounds each segment's vmsize and filesize up to the start of the next
segment. Nothing in the file moves; the padding bytes are already there. The
signature is then stale, so re-sign the app afterwards (see README, "On an
iPhone").

    python3 pad-segments.py build-ios/Payload/click-pocket.app/click-pocket
"""
import struct
import sys

PAGE = 0x4000
LC_SEGMENT_64 = 0x19


def pad(path):
    b = bytearray(open(path, 'rb').read())
    magic, _, _, _, ncmds, _, _, _ = struct.unpack_from('<IiiIIIII', b, 0)
    if magic != 0xfeedfacf:
        sys.exit(f'{path}: not a thin 64-bit Mach-O file')
    off, segs = 32, []
    for _ in range(ncmds):
        cmd, size = struct.unpack_from('<II', b, off)
        if cmd == LC_SEGMENT_64:
            name = b[off + 8:off + 24].rstrip(b'\0').decode()
            vmaddr, vmsize, fileoff, filesize = struct.unpack_from('<QQQQ', b, off + 24)
            segs.append((name, off, vmaddr, vmsize, fileoff, filesize))
        off += size
    changed = 0
    for i, (name, o, va, vs, fo, fs) in enumerate(segs):
        if name in ('__PAGEZERO', '__LINKEDIT') or i + 1 == len(segs):
            continue
        _, _, nva, _, nfo, _ = segs[i + 1]
        nvs = -(-vs // PAGE) * PAGE
        nfs = min(-(-fs // PAGE) * PAGE, nvs) if fs else 0
        if va + nvs > nva or (fs and fo + nfs > nfo):
            sys.exit(f'{path}: {name} cannot grow to a whole page without overlapping the next segment')
        if (nvs, nfs) != (vs, fs):
            print(f'{name:14} vmsize {vs:#x} -> {nvs:#x}, filesize {fs} -> {nfs}')
            struct.pack_into('<Q', b, o + 24 + 8, nvs)
            struct.pack_into('<Q', b, o + 24 + 24, nfs)
            changed += 1
    if changed:
        open(path, 'wb').write(b)
    else:
        print(f'{path}: every segment is already whole pages')


if __name__ == '__main__':
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    pad(sys.argv[1])
