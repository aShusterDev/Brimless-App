#!/usr/bin/env python3
"""
Generates a deterministic, privacy-clean macOS Finder `.DS_Store` (`Bud1` B-tree)
for the Brimless DMG installer window.

Contains ONLY window chrome flags, icon view options, relative alias to
`/Volumes/Brimless/.background/background.tiff`, and icon positions for
`Brimless.app` and `Applications`. Zero host volume UUIDs, zero usernames,
zero local paths, and zero volume history.
"""

import plistlib
import struct
import sys
from pathlib import Path


def build_clean_alias_v2(
    volume_name: str,
    rel_dir: str,
    filename: str,
    parent_cnid: int = 0,
    file_cnid: int = 0,
) -> bytes:
    vol_bytes = volume_name.encode("ascii")
    file_bytes = filename.encode("ascii")
    assert len(vol_bytes) <= 27
    assert len(file_bytes) <= 63

    def tag_entry(tag: int, payload: bytes) -> bytes:
        pad = b"\x00" if (len(payload) % 2 == 1) else b""
        return struct.pack(">hH", tag, len(payload)) + payload + pad

    carbon_path = f"{volume_name}:{rel_dir}:{filename}".encode("ascii")
    posix_rel = f"/{rel_dir}/{filename}".encode("utf-8")
    mount_path = f"/Volumes/{volume_name}".encode("utf-8")

    file_u16 = struct.pack(">H", len(filename)) + filename.encode("utf-16-be")
    vol_u16 = struct.pack(">H", len(volume_name)) + volume_name.encode("utf-16-be")

    tags = b"".join([
        tag_entry(0, rel_dir.encode("ascii")),
        tag_entry(2, carbon_path),
        tag_entry(14, file_u16),
        tag_entry(15, vol_u16),
        tag_entry(18, posix_rel),
        tag_entry(19, mount_path),
        struct.pack(">hH", -1, 0),
    ])

    total_len = 150 + len(tags)
    header = bytearray(150)
    struct.pack_into(">IHHH", header, 0, 0, total_len, 2, 0)
    header[10] = len(vol_bytes)
    header[11 : 11 + len(vol_bytes)] = vol_bytes
    struct.pack_into(">I2sHI", header, 38, 0, b"H+", 5, parent_cnid & 0xFFFFFFFF)
    header[50] = len(file_bytes)
    header[51 : 51 + len(file_bytes)] = file_bytes
    struct.pack_into(">IIIIhhIH10s", header, 114, file_cnid & 0xFFFFFFFF, 0, 0, 0, -1, -1, 0x00000D02, 0, b"\x00" * 10)
    return bytes(header) + tags


def encode_record(filename: str, code: bytes, rtype: bytes, payload: bytes) -> bytes:
    u16 = filename.encode("utf-16-be")
    out = struct.pack(">I", len(filename)) + u16 + code + rtype
    if rtype == b"blob":
        out += struct.pack(">I", len(payload)) + payload
    elif rtype == b"long":
        assert len(payload) == 4
        out += payload
    else:
        raise ValueError(f"Unsupported type: {rtype}")
    return out


def build_ds_store(
    volume_name: str = "Brimless",
    bg_dir: str = ".background",
    bg_file: str = "background.tiff",
    window_w: int = 660,
    window_h: int = 472,
    icon_size: float = 112.0,
    text_size: float = 13.0,
    app_pos: tuple[int, int] = (175, 214),
    apps_pos: tuple[int, int] = (485, 214),
    bookmark_bytes: bytes | None = None,
    parent_cnid: int = 0,
    file_cnid: int = 0,
) -> bytes:
    bwsp_plist = plistlib.dumps(
        {
            "ContainerShowSidebar": False,
            "ShowPathbar": False,
            "ShowSidebar": False,
            "ShowStatusBar": False,
            "ShowTabView": False,
            "ShowToolbar": False,
            "WindowBounds": f"{{{{240, 240}}, {{{window_w}, {window_h}}}}}",
        },
        fmt=plistlib.FMT_BINARY,
    )

    alias_bytes = build_clean_alias_v2(
        volume_name,
        bg_dir,
        bg_file,
        parent_cnid=parent_cnid,
        file_cnid=file_cnid,
    )
    icvp_plist = plistlib.dumps(
        {
            "arrangeBy": "none",
            "backgroundColorBlue": 1.0,
            "backgroundColorGreen": 1.0,
            "backgroundColorRed": 1.0,
            "backgroundImageAlias": alias_bytes,
            "backgroundType": 2,
            "gridOffsetX": 0.0,
            "gridOffsetY": 0.0,
            "gridSpacing": 100.0,
            "iconSize": float(icon_size),
            "labelOnBottom": True,
            "showIconPreview": True,
            "showItemInfo": False,
            "textSize": float(text_size),
            "viewOptionsVersion": 1,
        },
        fmt=plistlib.FMT_BINARY,
    )

    def iloc_blob(x: int, y: int) -> bytes:
        return struct.pack(">IIHH4s", x, y, 0xFFFFFFFF & 0xFFFF, 0xFFFF, b"\x00\x00\x00\x00")

    # Records MUST be sorted case-insensitively by filename, then by 4-char code.
    raw_records = [
        (".", b"bwsp", b"blob", bwsp_plist),
        (".", b"icvp", b"blob", icvp_plist),
        (".", b"vSrn", b"long", struct.pack(">I", 1)),
        ("Applications", b"Iloc", b"blob", iloc_blob(*apps_pos)),
        ("Brimless.app", b"Iloc", b"blob", iloc_blob(*app_pos)),
    ]
    if bookmark_bytes:
        raw_records.append((".", b"pBBk", b"blob", bookmark_bytes))
    raw_records.sort(key=lambda r: (r[0].lower(), r[1]))

    encoded = b"".join(encode_record(*r) for r in raw_records)
    # Leaf node: P=0 (leaf), count=len(raw_records), followed by records, padded to 4096 bytes.
    leaf_node = struct.pack(">II", 0, len(raw_records)) + encoded
    assert len(leaf_node) <= 4096
    leaf_block = leaf_node.ljust(4096, b"\x00")

    # DSDB superblock (32 bytes, padded to 64 bytes -> 2^6):
    # root_block_id=2, tree_height=0, record_count=len(raw_records), node_count=1, page_size=4096
    dsdb_block = struct.pack(">IIIII", 2, 0, len(raw_records), 1, 4096).ljust(64, b"\x00")

    # Allocator block layout (all offsets are relative to byte 4 after alignment header):
    #   Block 0 (root allocator info): offset 0x0800 (2048), size 2^11 = 2048
    #   Block 1 (DSDB superblock):     offset 0x0040 (64),   size 2^6  = 64
    #   Block 2 (B-tree leaf node):    offset 0x1000 (4096), size 2^12 = 4096
    # Total file size = 4 + 8192 = 8196 bytes.
    def make_addr(offset: int, log2_size: int) -> int:
        assert (offset & 0x1F) == 0
        return offset | log2_size

    block_addrs = [
        make_addr(0x0800, 11),  # Block 0: root allocator block
        make_addr(0x0040, 6),   # Block 1: DSDB
        make_addr(0x1000, 12),  # Block 2: B-tree leaf node
    ]

    # Build Block 0 (allocator directory):
    # - count=3, unknown=0, 256 block addresses (padded with 0)
    # - TOC: 1 entry ("DSDB" -> block 1)
    # - 32 free lists (power-of-2 buckets 0..31); mark unused gaps cleanly so macOS allocator is happy
    alloc = bytearray()
    alloc += struct.pack(">II", len(block_addrs), 0)
    for i in range(256):
        alloc += struct.pack(">I", block_addrs[i] if i < len(block_addrs) else 0)
    # TOC: 1 entry
    alloc += struct.pack(">I", 1)
    alloc += struct.pack(">B", 4) + b"DSDB" + struct.pack(">I", 1)
    # Free lists for buckets 0..31 (unused blocks in [0x0000..0x2000]):
    # Used: [0x0000..0x0020) header (32B), [0x0040..0x0080) DSDB (64B),
    #       [0x0800..0x1000) root (2048B), [0x1000..0x2000) leaf (4096B).
    # Free: 0x0020 (32B -> bucket 5), 0x0080 (128B -> bucket 7), 0x0100 (256B -> bucket 8),
    #       0x0200 (512B -> bucket 9), 0x0400 (1024B -> bucket 10)
    free_map = {
        5: [0x0020],
        7: [0x0080],
        8: [0x0100],
        9: [0x0200],
        10: [0x0400],
    }
    for bucket in range(32):
        offsets = free_map.get(bucket, [])
        alloc += struct.pack(">I", len(offsets))
        for off in offsets:
            alloc += struct.pack(">I", off)
    assert len(alloc) <= 2048
    root_block = bytes(alloc).ljust(2048, b"\x00")

    # Assemble complete file
    buf = bytearray(4 + 0x2000)
    # Alignment header (4 bytes) + Bud1 header (32 bytes at offset 4..36)
    struct.pack_into(">I4sIII16s", buf, 0, 1, b"Bud1", 0x0800, 2048, 0x0800, b"\x00" * 16)
    buf[4 + 0x0040 : 4 + 0x0080] = dsdb_block
    buf[4 + 0x0800 : 4 + 0x1000] = root_block
    buf[4 + 0x1000 : 4 + 0x2000] = leaf_block
    return bytes(buf)


def main() -> int:
    out_path = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("assets/dmg-dsstore")
    bookmark_bytes = None
    if len(sys.argv) > 2 and sys.argv[2]:
        bookmark_bytes = Path(sys.argv[2]).read_bytes()
    parent_cnid = int(sys.argv[3]) if len(sys.argv) > 3 and sys.argv[3] else 0
    file_cnid = int(sys.argv[4]) if len(sys.argv) > 4 and sys.argv[4] else 0
    out_path.parent.mkdir(parents=True, exist_ok=True)
    data = build_ds_store(
        bookmark_bytes=bookmark_bytes,
        parent_cnid=parent_cnid,
        file_cnid=file_cnid,
    )
    out_path.write_bytes(data)
    print(f"Generated .DS_Store at {out_path} ({len(data)} bytes, bookmark={'yes' if bookmark_bytes else 'no'})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
