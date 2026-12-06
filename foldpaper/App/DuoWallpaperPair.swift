import CoreGraphics

/// The sizes an export renders at on an iPhone Duo: one wallpaper for the outer display and one
/// for the inner, from the same shader at the same instant, so the picture carries on when the
/// phone opens.
///
/// Not part of Shader Lab: added for this app.
enum DuoWallpaperPair {
  /// The outer display, upright: 1398 × 2034 pixels at 3×
  static let outerPoints = CGSize(width: 466, height: 678)
  /// The inner display with the hinge upright: 2853 × 2007 pixels at 3×
  static let innerPoints = CGSize(width: 951, height: 669)

  /// The outer display's size, then the inner's. The display the app is on is measured rather
  /// than assumed; the other one comes from the sizes above.
  /// - Parameters:
  ///   - screen: The full window, in points, safe areas included.
  ///   - isCompact: A phone-width layout, which on a Duo means the outer display.
  static func points(for screen: CGSize, isCompact: Bool) -> [CGSize] {
    let current = WallpaperSize.points(for: screen, isCompact: isCompact)
    return isCompact ? [current, innerPoints] : [outerPoints, current]
  }
}
