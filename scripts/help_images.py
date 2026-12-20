"""Read JPEG dimensions without decoding pixels or requiring image libraries."""
import hashlib
import struct

VERSIONED_HELP_IMAGES = ("about-de.jpg", "about-en.jpg")


def versioned_help_manifest(assets, version, build):
    return {
        name: {
            "version": f"{version} ({build})",
            "sha256": hashlib.sha256((assets / name).read_bytes()).hexdigest(),
        }
        for name in VERSIONED_HELP_IMAGES
    }


def jpeg_dimensions(data):
    if not data.startswith(b"\xff\xd8"):
        raise ValueError("Invalid screenshot JPEG")
    offset = 2
    while offset + 4 <= len(data):
        if data[offset] != 255:
            break
        marker = data[offset+1]
        if marker == 255:
            offset += 1
            continue
        size = struct.unpack_from(">H", data, offset+2)[0]
        if size < 2 or offset+2+size > len(data):
            break
        if marker in (192,193,194,195,197,198,199,201,202,203,205,206,207) and size >= 8:
            height, width = struct.unpack_from(">HH", data, offset+5)
            if width and height:
                return width, height
            break
        offset += size+2
    raise ValueError("Missing screenshot JPEG dimensions")
