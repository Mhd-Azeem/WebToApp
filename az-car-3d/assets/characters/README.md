# Character assets
All four user-supplied GLB assets are stored losslessly in packed ZIP chunks. Run `python3 az-car-3d/tools/unpack_characters.py` from the repository root before opening the project locally. Android CI automatically reconstructs the GLBs, checks ZIP integrity and verifies the two playable character SHA-256 digests before import. No manual asset upload is required.
