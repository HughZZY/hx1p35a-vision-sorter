"""Deterministic digital video-link model.

This models packet packing, bounded DDR return latency and HDMI timing only;
it does not model MIPI/DDR/HDMI electrical behavior.
"""
from collections import deque


def pack_raw10(values):
    values = [int(v) & 0x3ff for v in values]
    out = bytearray()
    for i in range(0, len(values), 4):
        group = values[i:i + 4] + [0] * (4 - len(values[i:i + 4]))
        out.extend((v >> 2 for v in group))
        out.append(((group[0] & 3) | ((group[1] & 3) << 2) |
                    ((group[2] & 3) << 4) | ((group[3] & 3) << 6)))
    return bytes(out)


def unpack_raw10(data, count):
    out = []
    for p in range(0, len(data), 5):
        hi = data[p:p + 4]
        lo = data[p + 4] if p + 4 < len(data) else 0
        for j in range(4):
            if len(out) == count:
                return out
            out.append((hi[j] << 2) | ((lo >> (2 * j)) & 3))
    return out


def ddr_delay(values, delay_pattern=(0, 2, 1, 3)):
    pending = deque()
    out = []
    for i, value in enumerate(values):
        pending.append((i + delay_pattern[i % len(delay_pattern)], value))
        while pending and pending[0][0] <= i:
            out.append(pending.popleft()[1])
    while pending:
        out.append(pending.popleft()[1])
    return out


def hdmi_tokens(pixels, width, height):
    if len(pixels) != width * height:
        raise ValueError("pixel count does not match frame geometry")
    return [(x, y, pixels[y * width + x])
            for y in range(height) for x in range(width)]


def main():
    width, height = 8, 4
    source = [(i * 37 + 11) & 0x3ff for i in range(width * height)]
    packed = pack_raw10(source)
    assert unpack_raw10(packed, len(source)) == source
    returned = ddr_delay(source)
    assert returned == source
    tokens = hdmi_tokens(returned, width, height)
    assert len(tokens) == width * height
    assert tokens[0][:2] == (0, 0)
    assert tokens[-1][:2] == (width - 1, height - 1)
    print("video_link_model PASS raw10=%d bytes pixels=%d frames=1" %
          (len(packed), len(tokens)))


if __name__ == "__main__":
    main()
