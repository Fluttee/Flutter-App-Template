import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// The shortest side, in points, of a tablet. Matches
  /// `PhonePortraitLock.tabletShortestSide`, which does this on Android.
  private static let tabletShortestSide: CGFloat = 600

  /// Keeps phone-sized scenes in portrait and lets larger ones rotate, such
  /// as the inner screen of the iPhone Duo, while its cover screen stays in
  /// portrait.
  ///
  /// Info.plist allows only portrait on iPhone, so launch never shows a
  /// landscape frame first. Before iOS 27 that list applies all the time,
  /// which is fine: the iPhone Duo needs iOS 27.
  ///
  /// The scene is measured, not the screen: on the iPhone Duo, `UIScreen`
  /// still reports the cover screen while the app is on the inner screen.
  ///
  /// Swift asks for `override` because the Objective-C superclass declares
  /// `UIWindowSceneDelegate`, but Flutter does not implement this method, so
  /// it must not call `super`.
  @available(iOS 27.0, *)
  override func supportedInterfaceOrientations(for windowScene: UIWindowScene)
    -> UIInterfaceOrientationMask
  {
    if windowScene.traitCollection.userInterfaceIdiom == .pad {
      return .all
    }
    let size = windowScene.effectiveGeometry.coordinateSpace.bounds.size
    return min(size.width, size.height) >= Self.tabletShortestSide
      ? .allButUpsideDown : .portrait
  }

  /// Asks iOS for the orientations again when the scene moves to the other
  /// screen of a foldable. iOS may still keep the old orientation until the
  /// phone is turned. Flutter does not implement this either, so no `super`.
  @available(iOS 26.0, *)
  override func windowScene(
    _ windowScene: UIWindowScene,
    didUpdateEffectiveGeometry previousEffectiveGeometry: UIWindowScene.Geometry
  ) {
    windowScene.keyWindow?.rootViewController?
      .setNeedsUpdateOfSupportedInterfaceOrientations()
  }
}
