# Runtime high-detail assets

The game can fetch these GLB assets on first launch and cache them under
`user://carolina_assets/`. If a download fails or the device is offline before
the first successful download, the existing bundled prototype assets remain as
the fallback.

All listed models are released under CC0 1.0 and are usable in commercial
projects. Their source pages describe the exact model and license.

| Game use | Model | Source | License |
|---|---|---|---|
| Downtown buildings | Realistic City Building (19,750 triangles) | https://mint.gg/free-3d-models/realistic-city-building | CC0 1.0 |
| Residential buildings | Realistic House (18,800 triangles) | https://mint.gg/free-3d-models/realistic-house | CC0 1.0 |
| Smaller neighborhood buildings | Red Brick Cottage (19,602 triangles) | https://mint.gg/free-3d-models/red-brick-cottage | CC0 1.0 |
| Male player / pedestrians | Man Base Mesh, rigged version with walk and run clips | https://grab3d.com/models/characters/man-base-character/ | CC0 1.0 |
| Female pedestrians | Woman Base Mesh, rigged version with walk and run clips | https://grab3d.com/models/characters/woman-base-character/ | CC0 1.0 |

The building GLBs include embedded textures. The character assets are realistic
base meshes with simple starter clothing; they are not final custom streetwear
outfits. They replace the capsule people and low-poly building placeholders
when successfully cached.

The game currently streams the models from their source hosts at first launch.
A future packaging pass should vendor the verified GLBs into the project so
the shipped build does not depend on those hosts remaining online.

## Automated verification

The GitHub Actions pipeline downloads these five GLBs and imports them with Godot 4.4.1 before the main-scene smoke test. The rigged character imports are also checked for multiple animation clips.
