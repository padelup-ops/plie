import SwiftUI

@main
struct AppDefinition: App {
  @State private var model = PlaygroundModel()

  var body: some Scene {
    WindowGroup {
      ContentView(model: model)
        .duoRuntime()
        // Photos and thumbnails decode in the background instead of in view bodies
        .task { await model.prewarmImages() }
        // A canvas app: the home indicator fades after a moment idle and returns on a swipe.
        // At the scene root so nothing in the layout tree can get in its way.
        .persistentSystemOverlays(.hidden)
    }
  }
}
