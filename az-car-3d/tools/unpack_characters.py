"""Reassemble the losslessly transferred character archives before Godot import."""
from pathlib import Path
import hashlib
import io
import zipfile

root = Path(__file__).resolve().parents[1] / "assets" / "characters"
expected = {
    "main_male.glb": "c1ca06c793fda15959a2f9bacf3180bf69820e06e9f8884010087609ba7ff0f5",
    "main_female.glb": "1ce5908377a2f563872b5f4eb6533129259a351df6ebd86e7927209ab7896987",
}
for group, count, names in [
    ("main", 10, ("main_male.glb", "main_female.glb")),
    ("npc", 8, ("male_rigged.glb", "female_rigged.glb")),
]:
    parts = [root / "packed" / f"{group}.{i:02d}.part" for i in range(count)]
    data = b"".join(p.read_bytes() for p in parts)
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        bad = z.testzip()
        if bad:
            raise ValueError(f"Corrupt ZIP member: {bad}")
        for name in names:
            matches = [n for n in z.namelist() if Path(n).name == name]
            if len(matches) != 1:
                raise ValueError(f"Missing or ambiguous asset: {name}")
            content = z.read(matches[0])
            if content[:4] != b"glTF":
                raise ValueError(f"Invalid GLB: {name}")
            digest = hashlib.sha256(content).hexdigest()
            if name in expected and digest != expected[name]:
                raise ValueError(f"Checksum mismatch: {name}: {digest}")
            (root / name).write_bytes(content)
            print(name, len(content), digest)
