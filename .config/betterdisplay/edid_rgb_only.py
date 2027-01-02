import base64
import sys

edid = bytearray(base64.b64decode(sys.argv[1]))
edid[0x18] &= ~0x18 & 0xFF
edid[0x83] &= ~0x30 & 0xFF
for start in range(0, len(edid), 128):
    edid[start + 127] = (-sum(edid[start:start + 127])) & 0xFF
print(base64.b64encode(bytes(edid)).decode())
