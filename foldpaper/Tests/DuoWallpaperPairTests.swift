import CoreGraphics
import Testing
@testable import Foldpaper

@Suite("Duo wallpaper pair")
struct DuoWallpaperPairTests {
  @Test func onTheOuterDisplayTheInnerSizeIsAdded() {
    let sizes = DuoWallpaperPair.points(for: CGSize(width: 466, height: 678), isCompact: true)
    #expect(sizes == [CGSize(width: 466, height: 678), DuoWallpaperPair.innerPoints])
  }

  @Test func onTheInnerDisplayTheOuterSizeComesFirst() {
    let sizes = DuoWallpaperPair.points(for: CGSize(width: 951, height: 669), isCompact: false)
    #expect(sizes == [DuoWallpaperPair.outerPoints, CGSize(width: 951, height: 669)])
  }

  @Test func theOuterWallpaperIsUprightEvenFromLandscape() {
    let sizes = DuoWallpaperPair.points(for: CGSize(width: 678, height: 466), isCompact: true)
    #expect(sizes[0] == CGSize(width: 466, height: 678))
  }

  @Test func bothDisplaysHaveNearlyTheSameShape() {
    let outer = DuoWallpaperPair.outerPoints, inner = DuoWallpaperPair.innerPoints
    #expect(abs(outer.height / outer.width - inner.width / inner.height) < 0.05)
  }
}
