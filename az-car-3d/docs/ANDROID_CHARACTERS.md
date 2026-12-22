# Android character preview

The supplied male and female glTF files each contain 52 skeletal joints and Idle, Walk, Run and Jump clips. Each is around 211,000 triangles, with material colors and no external textures. Their lossless GLB conversions must be added to:
- az-car-3d/assets/characters/male_rigged.glb
- az-car-3d/assets/characters/female_rigged.glb

The source adapter loads these assets for the playable character and a bounded number of nearby NPCs. Low graphics mode displays at most one detailed NPC while driving and no detailed NPCs while on foot; other pedestrians use the lightweight existing procedural model. High graphics mode permits up to two detailed NPCs. This is not mesh decimation. Physical device profiling is still needed. No vehicle entry, sitting or driving animation was supplied.

The dedicated Android preview workflow starts when character assets are pushed to this branch, validates imports, runs character and existing gameplay tests, builds a signed debug APK and uploads artifacts. It does not publish Windows builds or replace stable releases. The assets are not yet committed: the current GitHub connector supports text/blob payloads but cannot upload local file references. Upload the converted GLBs to the paths above to enable the build.
