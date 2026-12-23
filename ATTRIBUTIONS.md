# Attributions and licenses

## Bundled 3D models

The three sample models come from the [Khronos glTF Sample Assets](https://github.com/KhronosGroup/glTF-Sample-Assets)
collection. They were resized to a tabletop-friendly scale (~28 cm maximum dimension) and
grounded at the origin for this app; the geometry and materials are otherwise the original
sample assets. The original license files are kept verbatim in [`licenses/`](licenses/).

| App object | File | Source model | License (as shipped in the source asset) |
| --- | --- | --- | --- |
| Rubber Duck | `assets/models/duck.glb` | Duck (glTF Sample Assets) | **SCEA Shared Source License, Version 1.0** for the model files; the metadata/documentation is CC-BY-4.0. See [`licenses/Duck-LICENSE.md`](licenses/Duck-LICENSE.md). This license excludes logos and associated trademarks. |
| Low-Poly Fox | `assets/models/fox.glb` | Fox (glTF Sample Assets) | Model: **CC0 1.0 Universal**; rigging/animation and metadata: **CC-BY 4.0**. See [`licenses/Fox-LICENSE.md`](licenses/Fox-LICENSE.md). |
| Vintage Toy Car | `assets/models/toy_car.glb` | Toy Car (glTF Sample Assets) | **CC0 1.0 Universal** (model and metadata). See [`licenses/ToyCar-LICENSE.md`](licenses/ToyCar-LICENSE.md). |

License texts:
- SCEA Shared Source License, Version 1.0 — full text is linked from the source asset’s
  license file (`../../LICENSES/SCEA.txt` in the Khronos glTF Sample Assets repository).
- Creative Commons Zero 1.0 Universal — <https://creativecommons.org/publicdomain/zero/1.0/legalcode>
- Creative Commons Attribution 4.0 International — <https://creativecommons.org/licenses/by/4.0/legalcode>

If you replace a model, replace its attribution here and in `licenses/` as required by the
new asset’s license.

## Thumbnails, videos and catalog text

- `assets/thumbnails/duck.jpg`, `fox.jpg`, `toy_car.jpg` are 800×800 renders made for this
  app from the bundled models.
- `assets/videos/duck_showcase.mp4`, `fox_showcase.mp4`, `toy_car_showcase.mp4` are 5-second
  showcase clips generated for this app from the bundled models.
- The names, descriptions, parts and output text in `assets/data/objects.json` were
  written for this demo app (with the Rubber Duck fact based on the well-known history of
  rubber ducks).

## Fonts

| Font | Weights | License | License text in repo |
| --- | --- | --- | --- |
| **Space Grotesk** (display) | 500, 600, 700 | SIL Open Font License 1.1 | `assets/fonts/OFL-SpaceGrotesk.txt` |
| **Manrope** (body) | 400, 500, 600, 700 | SIL Open Font License 1.1 | `assets/fonts/OFL-Manrope.txt` |

## Flutter packages

Third-party packages are used under their respective licenses as published on pub.dev,
including `ar_flutter_plugin_plus`, `model_viewer_plus`, `video_player`,
`permission_handler` and `vector_math`. ARCore is provided by Google Play Services for AR
on Android, and ARKit is provided by Apple on iOS; neither is redistributed as a whole by
this app (the ARCore SDK binaries are bundled through the plugin’s dependencies).
