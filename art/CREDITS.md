# 3D model credits

Models are downloaded into art/models (git-ignored). Renders made with art/garage.py.

- **r1**: "Yamaha YZF-R1 RACE" by dragos12_ (@dragos12_), CC Attribution, https://sketchfab.com/3d-models/yamaha-yzf-r1-race-8a020dc63e3e41139a4d5eea651bdcbc
- **r6**: "2015 YAMAHA YZF-R6" by dragos12_ (@dragos12_), CC Attribution, https://sketchfab.com/3d-models/2015-yamaha-yzf-r6-123ac3a3757d4143944fa09f59ec341d
- **v4sp**: "2021 Ducati Panigale V4 SP" by Carlito (@brainlesszombie5), CC Attribution, https://sketchfab.com/3d-models/2021-ducati-panigale-v4-sp-8c0632e4c54249758114490390f0b73f
- **zx6r**: "Kawasaki ninja ZX-6R" by valvetin (@valvetin), CC Attribution, https://sketchfab.com/3d-models/kawasaki-ninja-zx-6r-4af2b6840b8045a5af5e8df8a85f04fa
- **s1000rr**: "BMW S1000RR 2019" by VTX (@VTX_car), CC Attribution-NonCommercial-ShareAlike, https://sketchfab.com/3d-models/bmw-s1000rr-2019-f842e86791ae4820aa7d45f76ecc94dc
- **brutale**: "MV Agusta Brutale 1000 Serie Oro 2019" by VTX (@VTX_car), CC Attribution-NonCommercial-ShareAlike, https://sketchfab.com/3d-models/mv-agusta-brutale-1000-serie-oro-2019-42f4de7b525646e39e0c68e63889df9e

S1000RR and Brutale use Sketchfab's converted GLB (4K textures); the originals ship with unwired materials.

# Environment

None: a plain lit studio (art/garage.py), no HDRI or textures. The R1's paddock stand is reused under the four bikes that ship without one.

# Live 3D (PitLane/Models)

- **r6.usdz, zx6r.usdz, r1.usdz, s1000rr.usdz, v4sp.usdz, brutale.usdz**: each exported from the model of the same name above with `PL_TRIS=120000 garage.py <bike> ... export` (simplified to 120k triangles, textures at 512 px). Same licence and credit as its model.
- **garage_env.jpg**: lighting for the live 3D view, from "Garage" by Poly Haven (CC0), https://polyhaven.com/a/garage
