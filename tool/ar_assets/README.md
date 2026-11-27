# AR face filter assets

The 12 AR face filters (owner, 2026-11-27: three each of Face Effects, Face Accessories, 3D Face Filters, Head Tracking) are drawn on the host's face by the phone,
inside the video, so every viewer sees them. Code: `android/app/src/main/kotlin/com/sabalive/in/ar/` (see `ArEngine.kt`). Assets: `android/app/src/main/assets/ar/`.

## What is in `assets/ar/`

| File | What | Where it came from |
|---|---|---|
| `face_landmarker.task` (3.76 MB) | Google's MediaPipe Face Landmarker (478 landmarks, 52 expression scores) | `https://storage.googleapis.com/mediapipe-models/face_landmarker/face_landmarker/float16/latest/face_landmarker.task`, Apache-2.0, SHA-256 `64184e229b263107bc2b804c6625db1341ff2bb731874b0bcc2fe6544e0bc9ff` |
| `meshes/crown.bin` + `crown.png` | the 3D golden crown | "CrownJeweled" of the OpenGameArt pack *Baubles* by FacadeGaikan, CC0 |
| `meshes/glasses_frame.bin`, `glasses_lens.bin` | the 3D rose-gold glasses | "glasses3" of *LowPoly Glasses Pack* by iPoly3D, CC0 |
| `meshes/butterfly.bin` + `butterfly.png` | the 3D butterfly (two wing poses) | *Butterfly (animated)* by Cestmir Dammer, CC0 |
| `sprites/*.png` | hearts, sparkle, glow, petal, blossom, pearl, halo, heart sunglasses, flower wreath | drawn by `sprites.dart` here (our own work) |
| `LICENSES.txt` | the record of the above | |

No free pack had hearts, flowers, pearls, a halo or heart sunglasses, which is why those are drawn in code.

## Rebuilding

**Sprites** (pure Dart, no network once `package:image` 4.9.2 is in the pub cache):

```bash
cd tool/ar_assets && dart pub get --offline && dart run sprites.dart <out dir>   # then copy the PNGs to assets/ar/sprites/
```

**3D models** (Blender 5.x; the downloaded `.blend` files are opened with `--disable-autoexec`, never run their scripts):

```bash
blender -b --disable-autoexec "<pack>.blend" --python blender/inspect_blend.py              # list objects, materials, animation
blender -b --disable-autoexec "<pack>.blend" --python blender/render_views.py -- <outdir> TEXTURE <object>   # look at it from 5 sides
blender -b --disable-autoexec "<pack>.blend" --python blender/export_meshes.py -- <crown|glasses|butterfly> <outdir>
```

`export_meshes.py` writes the app's own tiny binary (`MeshData.kt` documents the layout): model space is x right, y UP, z toward the viewer; the crown is 1 wide with its base at
y = 0; the glasses are 1 wide with the lens plane at z = 0 and the arms going back (-z); the butterfly is 1 wide (its wings open) with a second vertex pose (wings raised) for the flap.
The butterfly model's head points down its own y axis, which `Butterfly3d` turns half way round.

## How the filters are checked without a phone

* **Pure logic** (JVM, `./gradlew :app:testDebugUnitTest` in `android/`): frame mapping both ways, face axes from landmarks (yaw / pitch / roll read back with the right signs),
  the model files, the lighting, every effect's behaviour (`ArMathTest`, `FaceGeometryTest`, `MeshDataTest`, `ArEffectsTest`).
* **Pictures**: `ArPreviewTest`, `ArModelsPreviewTest` and `ArBoardTest` draw the effects with a software renderer (the same effect code and the same lighting maths as the phone; `src/test/.../SoftwareCanvas.kt`) into `android/app/build/ar-previews/`.
  `ArBoardTest` uses REAL faces: put `photoN.png` and `photoN.json` (MediaPipe landmarks and blendshapes) in `android/app/build/ar-board/`. Make the JSON with MediaPipe's own JavaScript build in a browser:
  `python3 board/server.py` (a localhost-only server that saves what the page posts), open `board/detect.html` (loads `@mediapipe/tasks-vision` from jsDelivr and the model from the folder).
  Photos of people never go in git.
* **Shaders**: `python3 check_shaders.py <glslc> <scratch>` (from `sabalive/`) translates every shader to desktop GLSL and compiles it with the NDK's `glslc`, and checks that a deliberately broken copy is rejected.
* **Not checked here**: the OpenGL calls themselves, the camera's real texture matrix and rotation, speed and heat. That needs a real phone (HANDOFF.md).
