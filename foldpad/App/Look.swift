import SwiftUI

/// The look of foldpad.netlify.app, so that the app reads as the same thing: black, a warm white, a grey, hairlines
/// and one lavender accent; Instrument Serif for what is said big, Instrument Sans to read, JetBrains Mono in small
/// capitals for labels. The fonts are the site's own (App/Fonts, under the SIL Open Font License).
enum Look {
    static let ink = Color(red: 0xEC / 255, green: 0xE8 / 255, blue: 0xDF / 255)
    static let dim = Color(red: 0x8A / 255, green: 0x8A / 255, blue: 0x85 / 255)
    static let line = Color(red: 0x23 / 255, green: 0x23 / 255, blue: 0x23 / 255)
    static let accent = Color(red: 0x9F / 255, green: 0xB2 / 255, blue: 0xFF / 255)

    static func serif(_ size: CGFloat, italic: Bool = false) -> Font {
        .custom(italic ? "InstrumentSerif-Italic" : "InstrumentSerif-Regular", size: size, relativeTo: .title)
    }

    static func sans(_ size: CGFloat = 17) -> Font {
        .custom("InstrumentSans-Regular", size: size, relativeTo: .body)
    }

    static func mono(_ size: CGFloat = 12) -> Font {
        .custom("JetBrainsMono-Regular", size: size, relativeTo: .caption)
    }
}

/// Serif, with the *words between stars* in italics, as the site sets its headlines.
func serifLine(_ text: String, size: CGFloat) -> Text {
    var line = Text("")
    for (index, part) in text.components(separatedBy: "*").enumerated() where !part.isEmpty {
        line = line + Text(part).font(Look.serif(size, italic: index % 2 == 1))
    }
    // foregroundColor, not foregroundStyle: only the first gives back a Text before iOS 17.
    return line.foregroundColor(Look.ink)
}

/// The site's labels: mono, capitals, spaced out.
func mono(_ text: String, _ color: Color = Look.dim, size: CGFloat = 12) -> Text {
    Text(text.uppercased()).font(Look.mono(size)).tracking(size * 0.08).foregroundColor(color)
}

/// A hairline across the page.
struct Hairline: View {
    var body: some View {
        Rectangle().fill(Look.line).frame(height: 1)
    }
}

/// One part of the page, as on the site: a hairline, its label (« 01 — Activer »), then what it says.
struct Part<Content: View>: View {
    let label: String
    let content: Content

    init(_ label: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Hairline()
            mono(label).padding(.top, 13)
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.top, 30)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 76)
    }
}

/// The site's button: a rectangle drawn with a hairline of ink, its words in mono capitals. Pressed, it fills.
struct OutlineButton: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Look.mono(12))
            .tracking(0.96)
            .textCase(.uppercase)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 22)
            .padding(.vertical, 15)
            .foregroundStyle(configuration.isPressed ? Color.black : Look.ink)
            .background(configuration.isPressed ? Look.ink : Color.clear)
            .overlay(Rectangle().stroke(Look.ink, lineWidth: 1))
            .opacity(isEnabled ? 1 : 0.4)
    }
}
