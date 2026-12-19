"""Reassemble the losslessly transferred character archives before Godot import."""
from pathlib import Path
import hashlib
import io
import zipfile

root = Path(__file__).resolve().parents[1] / "assets" / "characters"
expected = {
    "main_male.glb": "51492d5b04c075eebe2deb5c8c955872326991059f7083479b33795c05f17cb0",
    "main_female.glb": "f6458f04242c5adb4341f5b70d2f6b71c93bcd36a4eb1e5f7d6c02b842810d6b",
}
for group, count, names in [
    ("smooth", 11, ("main_male.glb", "main_female.glb")),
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
