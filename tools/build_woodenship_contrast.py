"""Build WoodenShip_A_Contrast.glb: same normalized mesh as WoodenShip_A.glb,
with the contrast-enhanced basecolor JPEG embedded so Roblox's model importer
generates a valid SurfaceAppearance texture set (separate Image uploads can lag
behind moderation/content delivery)."""
import json
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "assets", "models", "woodenship", "WoodenShip_A.glb")
CONTRAST = os.path.join(ROOT, "assets", "models", "woodenship", "textures", "woodenship_basecolor_2048_contrast.jpg")
DST = os.path.join(ROOT, "assets", "models", "woodenship", "WoodenShip_A_Contrast.glb")

data = open(SRC, "rb").read()
magic, version, length = struct.unpack_from("<4sII", data, 0)
assert magic == b"glTF" and version == 2
off = 12
chunks = []
while off < length:
    clen, ctype = struct.unpack_from("<II", data, off)
    off += 8
    chunks.append((ctype, data[off:off + clen]))
    off += clen
j = json.loads(chunks[0][1].decode("utf-8"))
bin_data = bytearray(chunks[1][1])

# Replace the image bufferView whose image name contains basecolor.
replacement = open(CONTRAST, "rb").read()
replaced = False
for img in j.get("images", []):
    if "basecolor" in (img.get("name") or "").lower():
        bv = j["bufferViews"][img["bufferView"]]
        start = bv.get("byteOffset", 0)
        old_len = bv["byteLength"]
        # In-place only if same-or-smaller and adjust the remaining buffer? Simpler rebuild whole buffer.
        replaced = True
        target_bv = img["bufferView"]
        break
assert replaced, "basecolor image not found"
new_bin = bytearray()
new_views = []
for idx, bv in enumerate(j["bufferViews"]):
    start = bv.get("byteOffset", 0)
    blob = bytes(bin_data[start:start + bv["byteLength"]])
    if idx == target_bv:
        blob = replacement
    while len(new_bin) % 4:
        new_bin.append(0)
    nbv = dict(bv)
    nbv["byteOffset"] = len(new_bin)
    nbv["byteLength"] = len(blob)
    new_bin.extend(blob)
    new_views.append(nbv)
j["bufferViews"] = new_views
j["buffers"] = [{"byteLength": len(new_bin)}]
jbytes = json.dumps(j, separators=(",", ":")).encode("utf-8")
while len(jbytes) % 4:
    jbytes += b" "
while len(new_bin) % 4:
    new_bin.append(0)
total = 12 + 8 + len(jbytes) + 8 + len(new_bin)
with open(DST, "wb") as f:
    f.write(struct.pack("<4sII", b"glTF", 2, total))
    f.write(struct.pack("<II", len(jbytes), 0x4E4F534A))
    f.write(jbytes)
    f.write(struct.pack("<II", len(new_bin), 0x004E4942))
    f.write(new_bin)
print("WROTE", DST, os.path.getsize(DST))
