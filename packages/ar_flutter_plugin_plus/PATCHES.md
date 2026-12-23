# Local patches to `ar_flutter_plugin_plus` 1.1.3

This folder is a vendored copy of
[`ar_flutter_plugin_plus` 1.1.3](https://pub.dev/packages/ar_flutter_plugin_plus)
(upstream: <https://github.com/FranzGraaf/ar_flutter_plugin_plus>), licensed under
the license in [`LICENSE`](LICENSE). It is wired into the app as a path dependency in
[`../../pubspec.yaml`](../../pubspec.yaml).

The Dart library and the Android native code are **unchanged**. The iOS native code
carries three small changes so that tapping anywhere in the AR view can place an object,
not only taps that land on an already-detected flat plane.

## iOS changes

### `ios/Classes/IosARView.swift` — `handleTap`

1. `.estimatedPlane` is added to the hit-test result types:

   ```swift
   planeTypes = ARHitTestResult.ResultType([.existingPlaneUsingGeometry, .estimatedPlane, .featurePoint])
   ```

   ARKit can return an estimated-plane hit almost immediately, anywhere the camera
   points, even before it has detected a plane. Existing tracked planes and feature
   points are still returned as before.

2. When a tap produces no hit results at all (for example, pointing at the sky), the
   plugin now calls `onPlaneOrPointTap` with an empty list instead of doing nothing:

   ```swift
   if (serializedPlaneAndPointHitResults.count != 0) {
       self.sessionManagerChannel.invokeMethod("onPlaneOrPointTap", arguments: serializedPlaneAndPointHitResults)
   } else {
       self.sessionManagerChannel.invokeMethod("onPlaneOrPointTap", arguments: [Any]())
   }
   ```

   The app receives the callback and places the object a fixed distance in front of
   the camera, using the camera pose reported by the unchanged `getCameraPose` method.

### `ios/Classes/Serialization/Serializers.swift` — `serializeHitResult`

`.estimatedPlane` hits are serialized as the free-placement `point` type (`2`), not as
a tracked `plane` (`1`), so the app places the object upright at the estimated point
rather than aligning it to a guessed plane orientation:

```swift
} else if (result.type == .featurePoint || result.type == .estimatedPlane) {
    hitResult["type"] = 2 // Type point
```

## Android

No native changes are needed. ARCore already reports feature-point hits as `point`
results and calls `onPlaneOrPointTap` on every tap (with an empty list when nothing was
hit), so the Dart side's placement logic handles tap-anywhere placement.

## Updating

To move to a newer upstream version, replace this folder with the new release and
re-apply the three small edits above — each is marked with a
`[AR Object Viewer patch]` comment in the iOS source.
