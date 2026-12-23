# AR Object Viewer

A dark, Material 3 Flutter app that turns a bundled catalog of local 3D objects into an
augmented-reality experience: browse a **Library**, study an object on a **Detail** screen
with an interactive 3D preview, then place it on a real surface through the **AR** screen.

Everything runs on-device from bundled assets. There is no login, database, admin panel,
backend or network content.

---

## 1. What you get

| Screen | What it does |
| --- | --- |
| **Library** | Responsive grid of object cards (thumbnail, name, category) with live search, category filter chips built from the catalog, loading / empty / error states, and pull-to-retry on failure. |
| **Detail** | Interactive 3D preview (`model_viewer_plus`) on a designed stage, description, “Parts” breakdown, and the primary **View in AR** button. Preview loading and load-failure states with a retry button. |
| **AR** | Camera view with plane detection. Tap **anywhere** — a flat surface, a feature point or open space in front of the camera — to place the object, **drag to move**, **twist two fingers to rotate**, and use the **− / +** stepper to resize. Overlay toolbar: **Info**, **Video**, **Output**, **Reset**, **Back**. |

AR failure states are handled explicitly instead of leaving a blank camera:

- device does not support AR
- ARCore (Google Play Services for AR) is not installed / needs an update, with an
  **Install from Play Store** button and an automatic re-check when you return to the app
- camera permission denied → permanently denied (with **Open settings**) → restricted
- AR session fails to start or times out (with a readable reason and **Try again**)
- tracking paused / stopped (too dark, moving too fast, not enough surface detail…)
- tap that does not hit anything yet, anchor failure, node placement failure
- tracking hint adapts to ARCore tracking state and tracking-failure reason

---

## 2. Plugins, versions and why

All versions are pinned in [`pubspec.yaml`](pubspec.yaml) and resolved with
`flutter pub get`.

| Package | Version | Used for | Why this one |
| --- | --- | --- | --- |
| **`ar_flutter_plugin_plus`** | `^1.1.3` (vendored to `packages/ar_flutter_plugin_plus`) | ARCore (Android) + ARKit (iOS) camera session, plane detection, hit testing, anchors, local `.glb` nodes, pan/rotation gestures | The actively maintained fork of `ar_flutter_plugin`. It supports local GLB nodes (`NodeType.localGLB`), horizontal + vertical plane detection, plane and feature-point hit results on both platforms, and geospatial/cloud extras this app simply does not enable. Chosen over `ar_flutter_plugin` (unmaintained), `arkit_plugin`/`arcore_flutter_plugin` (single platform only) and Scene Viewer / Quick Look deep links (which leave the app and cannot provide custom overlay buttons or in-app placement control). |
| `model_viewer_plus` | `^1.10.0` | Interactive 3D preview on the Detail screen | Wraps Google’s `<model-viewer>`; loads the same local `.glb` asset with orbit, auto-rotate, shadows and environment lighting, and exposes JS channels so the app can show its own loading / error / retry UI. |
| `video_player` | `^2.14.1` | Local showcase clip in the AR **Video** sheet | First-party Flutter plugin for asset video playback with a custom dark player UI. |
| `permission_handler` | `^12.0.3` | Camera permission states (`denied`, `permanentlyDenied`, `restricted`) and `openAppSettings()` | Required by `ar_flutter_plugin_plus` 1.1.3 (`^12.0.1`); also gives the app explicit control over the permission UX before the AR view is mounted. |
| `vector_math` | `^2.2.0` | `Vector3` / `Matrix4` for AR node transforms | Already used by the AR plugin; declared directly because the AR screen manipulates node scale and transforms. |

**Why the AR plugin was chosen, in one line:** it is the only maintained Flutter plugin
that does local `.glb` loading, plane hit-testing, anchors and gestures on **both** Android
(ARCore) and iOS (ARKit) behind one Dart API, which is what this brief needs.

> **Flutter 3.50 note.** The Flutter 3.50 project template imports `material_ui` without
> declaring it, while `ar_flutter_plugin_plus` imports `package:flutter/material.dart`.
> Mixing the two breaks the plugin’s `Theme` / `ScaffoldMessenger` lookups in the AR views,
> so every Dart file in `lib/` imports `package:flutter/material.dart`. The analyzer reports
> `deprecated_member_use` info diagnostics for that library in this SDK; each file starts
> with `// ignore_for_file: deprecated_member_use` to keep `flutter analyze` clean.

> **Vendored plugin.** `ar_flutter_plugin_plus` 1.1.3 is copied into
> `packages/ar_flutter_plugin_plus` with small iOS patches so tapping anywhere places an
> object (`packages/ar_flutter_plugin_plus/PATCHES.md`). Android is unchanged. To update,
> replace the folder and re-apply the iOS edits.

---

## 3. Requirements

- Flutter 3.50+ (Dart 3.14+), tested with Flutter 3.50.4 / Dart 3.14.4
- **Android:** Android 7.0 (API 24) or newer, a Google Play–certified device with ARCore
  support, Google Play Services for AR installed, and Google Play Store available. Build
  with JDK 17+ (AGP 9 / Gradle 9.5). The project uses `compileSdk = 36`,
  `minSdk = 24`, target SDK 36.
- **iOS:** iOS 15.0+ on an ARKit-capable device; build on macOS with Xcode + CocoaPods.
- A physical device is required to test AR; emulators/simulators have no working AR camera.

---

## 4. Run it

```bash
flutter pub get
flutter devices
flutter run --release        # recommended on Android for smooth ARCore tracking
```

For everyday UI work without AR:

```bash
flutter run --debug
```

If your shell does not already know where the SDKs are (Windows example):

```powershell
$env:ANDROID_HOME = "$env:LOCALAPPDATA\Android\Sdk"
$env:JAVA_HOME = "<path to JDK 17 or newer>"
```

### iOS (on macOS)

```bash
flutter pub get
cd ios && pod install && cd ..
flutter run --release -d <ios-device-id>
```

Open `ios/Runner.xcworkspace` in Xcode once to select your Apple Developer team for signing.

### Tests and analysis

```bash
flutter analyze              # No issues found!
flutter test                 # 46 tests: models, repository, support service, placement resolver, widget flows
```

The Android **debug** and **release** APKs were both built successfully during development
(`flutter build apk --debug`, `flutter build apk --release`). The outputs are in
`build/app/outputs/flutter-apk/` (`app-debug.apk`, `app-release.apk`; release is ~71 MB as
a universal APK containing all ABIs, or build with `--split-per-abi` for smaller files).
iOS compilation and real device AR runtime were not run in this environment (Windows, no
physical AR device) — see the checklist in section 9.

---

## 5. Platform configuration (already applied)

### Android

| File | What was set |
| --- | --- |
| `android/app/build.gradle.kts` | `minSdk = 24`; Java/Kotlin 17; release build type `isDebuggable = false` (the AR plugin recommends this for reliable ARCore tracking); debug signing for release so `flutter run --release` works out of the box; explicit `com.google.ar:core:1.52.0` dependency (the plugin exposes ARCore only as `implementation`). |
| `android/app/src/main/AndroidManifest.xml` | `INTERNET` (needed by `model_viewer_plus`’s local server for the 3D preview), `CAMERA`; `ACCESS_FINE_LOCATION` from the plugin is explicitly removed with `tools:node="remove"`; `android.hardware.camera.ar` and `android.hardware.camera` declared `required="false"`; `glEsVersion 3.0` overridden to `required="false"` so the app installs on devices without AR; `<meta-data android:name="com.google.ar.core" android:value="optional"/>`; label **AR Object Viewer**; `<queries>` for the Play Store `market://` and `https://` links. |
| `android/app/src/main/kotlin/.../MainActivity.kt` | Method channel `com.arviewer.ar_object_viewer/ar_support`: `checkArSupport` asks `ArCoreApk.checkAvailability` (with short retries while it reports `UNKNOWN_CHECKING`) and answers `supported` / `needsInstall` / `unsupported`; `openArCoreInstall` opens the Play Store page for `com.google.ar.core` and falls back to the web listing. |

Why the extra channel? `ar_flutter_plugin_plus`’s own Android install flow returns success
when ARCore is missing (“install requested”) without starting the session, and never
re-initialises on resume. Checking availability first lets the app show a dedicated
“Install ARCore” screen, open the Play Store itself, and re-check automatically when the
user comes back.

### iOS

| File | What was set |
| --- | --- |
| `ios/Podfile` (new) | `platform :ios, '15.0'`, `use_frameworks!`, `use_modular_headers!`, post-install `IPHONEOS_DEPLOYMENT_TARGET = '15.0'` for all pods, and `PERMISSION_CAMERA=1` for `permission_handler` (no other permission code is compiled in). |
| `ios/Runner/Info.plist` | `NSCameraUsageDescription` explaining that the camera is used to detect flat surfaces and place 3D objects and that data stays on-device; display name **AR Object Viewer**. ARKit is intentionally **not** added as a required device capability, so non-ARKit devices can still install and use the library and 3D preview. |
| `ios/Runner.xcodeproj` | Deployment target is already `15.0` in the Flutter 3.50 template; left unchanged. |

---

## 6. How the AR screen works

1. **Pre-flight** — `ArSupportService.check()` (Android: native ARCore availability check;
   iOS: always supported on iOS 15+).
2. **Camera permission** — `Permission.camera.status` / `request()`. Every outcome has a
   screen: denied (allow again), permanently denied (open Settings; the screen re-checks
   when the app resumes), restricted (explanation, back to preview).
3. **Mount** — a fresh `ARView` is created and `ARSessionManager.onInitialize` runs with
   horizontal + vertical planes, plane visuals on, feature points/world origin off, custom
   scan UI instead of the plugin guide, taps + pans + rotation enabled. A 15 s startup
   timeout and the platform error handler move the screen to a readable failure state.
4. **Scan & tap** — plane visuals are shown so you can see tracked surfaces, but they are
   not required. Tap a flat surface to snap the object to it, tap open space or a feature
   point to place it freely, or tap when nothing is hit to place the object straight ahead
   of the camera. The app resolves every hit result through `ArPlacementResolver`.
5. **Place** — resolved through `lib/services/ar_placement.dart`: tracked-plane hits keep
   the upright orientation of the surface; point/estimated-plan hits place the object
   upright at that spot; a no-hit tap places it 1.5 m in front of the camera. Then
   `ARPlaneAnchor(transformation: placement.transform)` → `ARAnchorManager.addAnchor` →
   `ARNode(type: localGLB, uri: assets/models/…)` → `ARObjectManager.addNode(node,
   planeAnchor: anchor)`. Failures at either step are reported and cleaned up.
6. **Move / rotate / resize** — one-finger drag pans the node, two-finger twist rotates it
   natively; `onPanEnd` / `onRotationEnd` keep the Dart-side transform in sync so the
   **− / +** stepper can set `node.scale` while keeping position and rotation.
7. **Reset** — removes the node and anchor; the next tap places the object again at 100 %.
8. **Leave** — managers are retired and `ARSessionManager.dispose()` is called; callbacks
   are generation-guarded so late native events are ignored.

The **Info**, **Video** and **Output** buttons open bottom sheets with the object’s parts
and description, the bundled showcase clip, and the typed `output` payload (`fact`,
`detail`, `spec`, or any other JSON shape).

### Why the − / + stepper instead of pinch-to-scale?

`ar_flutter_plugin_plus` 1.1.3 implements drag-to-pan and two-finger rotation, but has no
pinch-to-scale gesture in its Android or iOS native code. The stepper drives the same node
scale transform directly and gives visible feedback (35 % → 300 % in steps), without
forking the plugin.

### Tap-anywhere placement

The default `ar_flutter_plugin_plus` hit tests only return tracked-plane and feature-point
hits, so taps on empty walls or open space were ignored. This app patches the iOS side of
the vendored plugin to also return ARKit estimated-plane hits (serialized as free-placement
points) and to call the tap callback even on a miss. The Dart side then:

1. Prefers a tracked plane hit (object snaps to the surface).
2. Falls back to the first point/estimated hit (object floats at that spot).
3. When nothing is hit, queries the camera pose and places the object 1.5 m in front of it.

So no flat surface is ever required — the object appears wherever you point.

---

## 7. Replacing assets and editing the catalog

All content lives in `assets/` and is declared in `pubspec.yaml` (the folders
`assets/data/`, `assets/models/`, `assets/thumbnails/`, `assets/videos/` are listed, so new
files in those folders are picked up after a restart / rebuild).

```
assets/
  data/objects.json              <- catalog (2–3+ entries)
  models/
    duck.glb                     <- Rubber Duck
    fox.glb                      <- Low-Poly Fox
    toy_car.glb                  <- Vintage Toy Car
  thumbnails/
    duck.jpg                     <- 800x800
    fox.jpg
    toy_car.jpg
  videos/
    duck_showcase.mp4            <- 5 s, 960x540, H.264
    fox_showcase.mp4
    toy_car_showcase.mp4
```

**To replace or add an object:**

1. Put the new model at `assets/models/<id>.glb` (binary glTF 2.0, self-contained, PBR
   materials; for AR the sample models are normalised to ≈ 28 cm and grounded at the
   origin, so the 100 % scale shows a tabletop-sized object).
2. Put a square thumbnail at `assets/thumbnails/<id>.jpg` (or `.png`).
3. Put a short H.264/AAC clip at `assets/videos/<id>_showcase.mp4`.
4. Add an entry to `assets/data/objects.json`:

```json
{
  "id": "duck",
  "name": "Rubber Duck",
  "category": "Classic",
  "model": "assets/models/duck.glb",
  "thumbnail": "assets/thumbnails/duck.jpg",
  "description": "…",
  "parts": [
    { "label": "Orange bill", "info": "…" }
  ],
  "video": "assets/videos/duck_showcase.mp4",
  "output": { "type": "fact", "content": "…" }
}
```

Field rules enforced by `ARObject.fromJson` and `ObjectRepository`:

- `id`, `name`, `category`, `model`, `thumbnail`, `description`, `video` are required
  non-empty strings; `parts` is a non-empty list of `{label, info}`; `output` requires a
  non-empty `type` and a `content` that is not null.
- `output.content` may be a string (`fact`), a list (`detail`), a map (`spec`), or any
  other JSON value (rendered as formatted JSON).
- IDs must be unique.
- The catalog may be `{ "objects": [ … ] }` or a bare list.
- Every referenced asset must be packaged, and every model must start with a valid binary
  glTF header; otherwise the Library shows a clear error naming the object and path.

---

## 8. Project structure

```
lib/
  main.dart                      App entry, theme, Library as home
  models/ar_object.dart          ARObject, ARObjectPart, ARObjectOutput + fromJson
  services/
    object_repository.dart       Loads, validates and caches assets/data/objects.json
    ar_support_service.dart      ARCore availability + Play Store install channel
  screens/
    library_screen.dart          Search, category filters, responsive grid, states
    detail_screen.dart           ModelViewer preview, parts, View in AR
    ar_screen.dart               AR session lifecycle, placement, gestures, overlays
  theme/app_theme.dart           AppColors + AppTheme.dark (M3, dark ink + mint)
  widgets/
    object_card.dart             Library card with thumbnail + fallback
    part_tile.dart               Numbered part row
    circle_icon_button.dart      Glass-style round icon button
    ar_glass_panel.dart          Overlay panel + hint pill
    ar_tool_button.dart          Labelled AR toolbar button
    scan_reticle.dart            Animated corner-bracket scan reticle
    bottom_sheet_shell.dart      Shared sheet shell
    object_info_sheet.dart       Parts + description sheet
    object_video_sheet.dart      Video player sheet
    object_output_sheet.dart     Typed/flexible output renderer
    app_status_view.dart         Shared full-screen status / error layout
test/
  models_test.dart               Parsing + validation tests
  repository_test.dart           Real catalog + malicious/invalid bundle tests
  ar_support_service_test.dart   Platform-channel mapping tests
  widget_test.dart               Library list, search, empty state, error + retry
```

State management is deliberately simple: `StatefulWidget`s plus two small service classes
(`ObjectRepository`, `ArSupportService`); no state-management package, no persistence, no
backend.

---

## 9. Manual checklist on a physical device

Run `flutter run --release` on an ARCore-supported Android phone (or an ARKit iPhone via
macOS). Restart the app between “fresh install” permission tests (or clear app data /
uninstall), because camera permission state is remembered.

### Library & Detail (any device)

- [ ] App launches on the Library; three sample objects (Rubber Duck, Low-Poly Fox, Vintage
      Toy Car) show thumbnails, names and categories.
- [ ] Category chips show **All**, **Classic**, **Wildlife**, **Automotive** with counts;
      tapping a chip filters the grid.
- [ ] Typing in search filters by name and category; clearing restores all objects;
      nonsense text shows “Nothing matches that search” with a working **Clear filters**.
- [ ] Tapping a card opens Detail: the 3D preview loads, auto-rotates, and can be dragged
      vertically to orbit; description and three “Parts” rows are shown.
- [ ] Detail → **View in AR** opens the AR screen.

### AR happy path (ARCore / ARKit device)

- [ ] First entry asks for camera permission with the system dialog.
- [ ] After allowing, the camera preview appears and the scan UI shows “Tap anywhere to
      place” with the animated reticle. You do not need to find a plane first.
- [ ] Tap a table/floor places the object **on** the surface; tap a wall, open space or
      empty wall places it upright at that point or straight ahead of the camera.
- [ ] Dragging with one finger moves the object along the surface; turning the phone keeps
      the object anchored in place.
- [ ] Putting two fingers on the object and twisting rotates it around its vertical axis.
- [ ] **−** makes the object smaller and **+** bigger; the percentage label updates and
      changes pose is preserved (move/rotate again after scaling to confirm).
- [ ] **Reset** removes the object; tapping again places a fresh one at 100 %.
- [ ] **Info** opens the parts/description sheet; close it and the AR view keeps running.
- [ ] **Video** plays the object’s clip; play/pause and scrubbing work; closing the sheet
      stops playback.
- [ ] **Output** shows the payload: text for Rubber Duck, bullet list for Low-Poly Fox,
      key/value rows for Vintage Toy Car.
- [ ] **Back** (top-left circle or toolbar) returns to Detail; re-entering AR starts a
      fresh session; leaving and re-entering several times does not leak the camera
      session.
- [ ] Cover the camera or move to a dark area: a tracking warning appears (“It’s too dark
      here…” or similar); uncovering resumes tracking.
- [ ] Move the phone very quickly: an “excessive motion” warning appears, then clears.

### Error states

- [ ] **Permission denied (first refusal):** the “Camera access needed” screen appears
      with **Allow camera** (asks again) and **Not now** (returns to Detail).
- [ ] **Permission permanently denied:** refuse twice (Android) or refuse the system
      prompt (iOS). The “Camera access is turned off” screen offers **Open settings**;
      allowing Camera in system settings and switching back starts AR automatically (or
      use **I’ve allowed it — check again**).
- [ ] **Permission restricted:** on a device/profile with camera restrictions (iOS Screen
      Time, MDM) the “Camera is restricted” screen is shown with a way back.
- [ ] **AR unsupported:** on a non-AR device/emulator, the AR screen shows “AR isn’t
      available on this device” instead of crashing; Library and Detail still work.
- [ ] **ARCore missing/outdated (Android, optional):** on a device without Google Play
      Services for AR (or with it disabled), the “One more install is needed” screen
      appears; **Install from Play Store** opens the ARCore listing; after installing,
      returning to the app re-checks and proceeds to the camera permission/AR view.
- [ ] **Session start failure/timeout:** revoke camera while AR is opening, or block the
      camera with another app; the “AR couldn’t start” screen appears with **Try again**
      and **Back to 3D preview**; Try again re-mounts cleanly.
- [ ] **Bad catalog:** temporarily break `assets/data/objects.json` (invalid JSON, missing
      field, duplicate id, missing file, non-GLB model). The Library shows “Library
      couldn’t load” with the specific reason and a **Try again** button.
- [ ] **Bad model for 3D preview:** replace one `.glb` with a corrupt file; Detail shows
      the preview error state with **Retry** while the rest of the app still works (the
      catalog check catches the usual causes earlier).

### Lifecycle

- [ ] Press Home while in AR and return: the session resumes cleanly (or shows a readable
      failure with **Try again** instead of a frozen camera).
- [ ] Rotate the device in AR: overlay controls stay inside the safe area and remain
      tappable; the toolbar and stepper do not overlap the system gesture bar.
- [ ] With Android back gesture / iOS swipe-back from AR: returns to Detail, then Library.

---

## 10. Known limitations and notes

- **No pinch-to-scale.** `ar_flutter_plugin_plus` 1.1.3 does not implement a pinch
  gesture natively; resizing uses the **− / +** stepper (±35 %…300 %).
- **One object at a time.** Reset removes the current object before placing another; this
  keeps the interaction model and the overlay controls simple, as specified.
- **iOS `init` never replies.** The iOS side of `ar_flutter_plugin_plus` 1.1.3 runs
  `ARKit` setup but never calls the method-channel result for `init`. The AR screen waits
  briefly for the call to reach the platform, then treats the session as active while
  still listening for a platform error.
- **iOS tracking hints.** The iOS side does not emit `onTrackingState` events, so the scan
  hint stays on “Tap anywhere to place” until the first placement; Android shows live
  tracking state and failure reasons.
- **Android debug builds** set `debuggable=true`, which the AR plugin warns can disturb
  ARCore tracking on some devices (google-ar/arcore-android-sdk#1750). Use
  `flutter run --release` / the release APK for AR testing; `isDebuggable = false` is
  already set on the release build type.
- **Plugin build warning.** Flutter 3.50 prints a warning that `ar_flutter_plugin_plus`
  applies the Kotlin Gradle Plugin instead of Built-in Kotlin. The build currently succeeds
  with `android.builtInKotlin=false` in `android/gradle.properties`; a future Flutter
  release may require the plugin to migrate.
- **Location permission and geolocator.** `ar_flutter_plugin_plus` pulls in `geolocator`
  for its location manager and declares `ACCESS_FINE_LOCATION`. This app removes that
  permission in the manifest; the unused location service cannot obtain location and is
  never started.
- **Release signing.** The release build type signs with the debug keystore so
  `flutter run --release` works immediately. Add your own `signingConfig` before
  publishing to a store.
- **Not validated on hardware here.** This workspace is Windows without a physical
  ARCore/ARKit device, so the AR runtime, gesture feel and iOS build must be verified with
  the checklist above. Android debug + release APK builds, `flutter analyze` and all 46
  tests pass.
- **Vendored plugin.** `packages/ar_flutter_plugin_plus` holds a copy of
  `ar_flutter_plugin_plus` 1.1.3 with iOS-only changes for tap-anywhere placement
  (`PATCHES.md`). The Dart and Android sources are unchanged from pub.dev 1.1.3.
- **The vendored plugin adds ~12.6 MB to `packages/`** (prebuilt Filament/GLTF IO natives).
  `flutter pub get` resolves it as a path dependency, so no network fetch is needed for the
  plugin itself.

---

## 11. Attribution

Model, font and sample-content licenses are listed in [`ATTRIBUTIONS.md`](ATTRIBUTIONS.md);
the original model license files are kept in [`licenses/`](licenses/).
