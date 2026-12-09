import Foundation
import SafariServices

/// Foldpad's extension does all its work in the page (foldpad.js, wide.js). Nothing is asked of the app:
/// this handler only answers, as Safari requires one.
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    func beginRequest(with context: NSExtensionContext) {
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: ["ok": true]]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }
}
