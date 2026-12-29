import CoreGraphics
import QuittanceData
import QuittanceEngine
import QuittancePDF
import SwiftUI
import UIKit

/// Un document prêt à être montré et envoyé.
struct AppDocument: Hashable {
    enum Content: Hashable {
        case rent(RentDocument), letter(RevisionLetter)

        var pdf: Data {
            switch self {
            case .rent(let document): return DocumentPDF.data(for: document)
            case .letter(let letter): return DocumentPDF.data(for: letter)
            }
        }
    }
    let content: Content

    init?(_ issued: IssuedDocument) {
        if let rent = issued.rentDocument {
            content = .rent(rent)
        } else if let letter = issued.revisionLetter {
            content = .letter(letter)
        } else {
            return nil
        }
    }

    var title: String {
        switch content {
        case .rent(let document): return document.title
        case .letter(let letter): return letter.title
        }
    }

    var isReceipt: Bool {
        if case .rent(let document) = content { return document.kind == .recu }
        return false
    }

    /// Ce que VoiceOver lit à la place de l'image.
    var summary: String {
        switch content {
        case .rent(let document): return "\(document.title), \(document.subtitle). \(document.statement)"
        case .letter(let letter): return "\(letter.title). \(letter.conclusion[0])"
        }
    }

    var pdf: Data { content.pdf }

    /// Le PDF dans un dossier temporaire, avec le nom que verra le locataire.
    func file() -> URL? {
        let name: String
        switch content {
        case .rent(let document): name = document.fileName
        case .letter(let letter): name = letter.fileName
        }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Documents", isDirectory: true)
        let url = folder.appendingPathComponent(name)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try pdf.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// La page en image, avec ou sans la signature.
    func image(signed: Bool = true) -> UIImage {
        if case .rent(let document) = content, !signed { return PaperImages.image(of: .rent(document.unsigned)) }
        return PaperImages.image(of: content)
    }
}

/// Une image par document, gardée tant qu'elle sert. L'écran la redemande à chaque instant d'une animation : une image refaite
/// ralentirait la sortie du papier et la ferait paraître transparente, car SwiftUI fond deux images différentes l'une dans l'autre.
enum PaperImages {
    private final class Key: NSObject {
        let content: AppDocument.Content
        init(_ content: AppDocument.Content) { self.content = content }
        override var hash: Int { content.hashValue }
        override func isEqual(_ other: Any?) -> Bool { (other as? Key)?.content == content }
    }

    private static let cache = NSCache<Key, UIImage>()

    static func image(of content: AppDocument.Content) -> UIImage {
        let key = Key(content)
        if let known = cache.object(forKey: key) { return known }
        let image = render(content.pdf)
        cache.setObject(image, forKey: key)
        return image
    }

    private static func render(_ pdf: Data) -> UIImage {
        guard let provider = CGDataProvider(data: pdf as CFData), let page = CGPDFDocument(provider)?.page(at: 1) else { return UIImage() }
        let size = page.getBoxRect(.mediaBox).size
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.5
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            UIColor.white.setFill()
            // Un peu plus grand : la page A4 ne tombe pas juste en pixels, et le bord resterait noir.
            renderer.fill(CGRect(origin: .zero, size: size).insetBy(dx: -2, dy: -2))
            renderer.cgContext.translateBy(x: 0, y: size.height)
            renderer.cgContext.scaleBy(x: 1, y: -1)
            renderer.cgContext.drawPDFPage(page)
        }
    }
}

/// La durée du geste et de l'impression. La démonstration filmée se joue au ralenti, puis le montage la remet à vitesse réelle.
enum Motion {
    #if DEBUG
    static let pace: Double = Shot.requested == .demo ? 60 : 1
    #else
    static let pace: Double = 1
    #endif
}

extension Animation {
    /// La sortie du papier.
    static let paper = Animation.timingCurve(0.3, 0.1, 0.2, 1, duration: 1.1 * Motion.pace)
}

/// La fente d'où sort le papier. Elle reste à sa place : c'est le repère de l'écran d'accueil.
struct PrinterSlot: View {
    var body: some View {
        Capsule().fill(Theme.slot).frame(height: 12).padding(.horizontal, -8).accessibilityHidden(true)
    }
}

/// Le document qui sort de la fente. À l'impression, la page descend, puis la signature se trace.
struct PrintedPaper: View {
    let document: AppDocument
    let printing: Bool
    let open: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var out: CGFloat
    @State private var signed: CGFloat

    init(document: AppDocument, printing: Bool, open: @escaping () -> Void) {
        self.document = document
        self.printing = printing
        self.open = open
        _out = State(initialValue: printing ? 0 : 1)
        _signed = State(initialValue: printing ? 0 : 1)
    }

    var body: some View {
        Button(action: open) {
            Image(uiImage: document.image(signed: false))
                .resizable()
                .overlay {
                    // La même page, signée, découverte de gauche à droite : seule la signature change à l'œil.
                    Image(uiImage: document.image()).resizable().mask(alignment: .leading) {
                        GeometryReader { proxy in Rectangle().frame(width: proxy.size.width * signed) }
                    }
                }
                .aspectRatio(595.28 / 841.89, contentMode: .fit)
                .colorMultiply(document.isReceipt ? Theme.yellowPaper : Theme.whitePaper)
                .clipShape(.rect(bottomLeadingRadius: 4, bottomTrailingRadius: 4))
                .shadow(color: .black.opacity(0.14), radius: 10, y: 6)
                .visualEffect { [out] content, proxy in content.offset(y: (out - 1) * proxy.size.height) }
        }
        .buttonStyle(.plain)
        // La page reste cachée au-dessus de la fente ; les marges laissent passer son ombre.
        .padding([.horizontal, .bottom], 20)
        .clipped()
        .padding([.horizontal, .bottom], -20)
        .accessibilityLabel(document.summary)
        .accessibilityHint("Ouvre le document en grand")
        .task {
            guard printing, out == 0 else { return }
            guard !reduceMotion else {
                (out, signed) = (1, 1)
                return
            }
            withAnimation(.paper) { out = 1 }
            try? await Task.sleep(for: .seconds(1.15 * Motion.pace))
            withAnimation(.easeInOut(duration: 0.8 * Motion.pace)) { signed = 1 }
        }
        .sensoryFeedback(.impact(weight: .light), trigger: signed)
    }
}
