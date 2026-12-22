# Colombo dense city expansion

Based on the released Colombo edition, this upgrade adds 144 procedural buildings along the existing north and south routes, in addition to the downtown district and roadside buildings. Building heights vary from 2 to 12 floors; offices, hotels, residential blocks and commercial buildings have dimensional glass bands, mullions, balcony rails, canopies, roof parapets and rooftop machinery. The original downtown buildings are taller too.

New plots stay between the original road corridors. Terrain and tree generation reserve those parcels. Buildings use simple solid collision bodies, and decorative geometry uses shared spatially grouped MultiMesh batches. Higher graphics settings extend the camera and fog horizon; low settings retain the existing shorter distance. No photogrammetry, new network assets, new roads, traffic behavior or drivetrain changes are included.

The existing headless test suite now checks building count and rooftop collision. Run the Godot 4.5.1 headless checks before publishing, and benchmark on Android and Windows. This branch has not been runtime validated yet.
