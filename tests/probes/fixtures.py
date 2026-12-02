"""Generate bounded synthetic evidence; no captured traffic or external inputs."""
import struct
import zlib
from pathlib import Path

out = Path("/work")
marker = b"ASRC-CONFORMANCE\n"
(out / "marker.txt").write_bytes(marker)

disk = bytearray(2881 * 512)
disk[446:462] = struct.pack("<B3sB3sII", 0, b"\0\x02\0", 1, b"\xfe\xff\xff", 1, 2880)
disk[510:512] = b"\x55\xaa"
volume = memoryview(disk)[512:]
volume[:11] = b"\xeb\x3c\x90ASRCFAT "
struct.pack_into("<HBHBHHBHHHII", volume, 11, 512, 1, 1, 2, 224, 2880, 0xF0, 9, 18, 2, 1, 0)
volume[510:512] = b"\x55\xaa"
for sector in (1, 10):
    volume[sector * 512:sector * 512 + 5] = b"\xf0\xff\xff\xff\x0f"
entry = 19 * 512
volume[entry:entry + 11] = b"MARKER  TXT"
volume[entry + 11] = 0x20
struct.pack_into("<H", volume, entry + 26, 2)
struct.pack_into("<I", volume, entry + 28, len(marker))
volume[33 * 512:33 * 512 + len(marker)] = marker
(out / "disk.img").write_bytes(disk)

ethernet = bytes.fromhex("0200000000020200000000010800")
ip = struct.pack("!BBHHHBBH4s4s", 0x45, 0, 28 + len(marker), 0, 0, 64, 17, 0,
                 bytes([192, 0, 2, 1]), bytes([198, 51, 100, 2]))
udp = struct.pack("!HHHH", 12345, 54321, 8 + len(marker), 0)
packet = ethernet + ip + udp + marker
pcap = struct.pack("<IHHIIII", 0xA1B2C3D4, 2, 4, 0, 0, 65535, 1)
pcap += struct.pack("<IIII", 0, 0, len(packet), len(packet)) + packet
(out / "sample.pcap").write_bytes(pcap)

def chunk(kind, data):
    return struct.pack("!I", len(data)) + kind + data + struct.pack("!I", zlib.crc32(kind + data))

png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack("!IIBBBBB", 1, 1, 8, 2, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(b"\0\0\0\0")) + chunk(b"IEND", b"")
(out / "pixel.png").write_bytes(png)
