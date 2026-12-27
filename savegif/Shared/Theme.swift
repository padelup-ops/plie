// SAVEGIF : les couleurs et les formes du site (vert citron, vert forêt, pastilles arrondies).
import SwiftUI
import UIKit

enum Theme {
    static let lime = Color(red: 0x9f / 255, green: 0xe8 / 255, blue: 0x70 / 255)
    static let forest = Color(red: 0x16 / 255, green: 0x33 / 255, blue: 0x00 / 255)
    static let mist = Color(red: 0xf2 / 255, green: 0xf2 / 255, blue: 0xf2 / 255)
    static let gray = Color(red: 0x73 / 255, green: 0x73 / 255, blue: 0x73 / 255)
    static let pale = Color(red: 0xa3 / 255, green: 0xa3 / 255, blue: 0xa3 / 255)
    static let red = Color(red: 0xd9 / 255, green: 0x2d / 255, blue: 0x20 / 255)
}

/// Le logo du site : « Save » puis « GIF » sur une pastille citron.
struct Logo: View {
    var size: CGFloat = 24

    var body: some View {
        HStack(spacing: size * 0.08) {
            Text("Save")
            Text("GIF")
                .padding(.horizontal, size * 0.25)
                .background(Theme.lime, in: RoundedRectangle(cornerRadius: size * 0.33, style: .continuous))
        }
        .font(.system(size: size, weight: .heavy))
        .tracking(-0.8)
        .foregroundStyle(Theme.forest)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("SaveGIF")
    }
}

struct PillButtonStyle: ButtonStyle {
    enum Kind { case dark, lime, soft }
    var kind: Kind = .dark
    var compact = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: compact ? 14 : 15, weight: .bold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.vertical, compact ? 10 : 15)
            .padding(.horizontal, compact ? 16 : 18)
            .frame(maxWidth: compact ? nil : .infinity)
            .foregroundStyle(kind == .dark ? Color.white : Theme.forest)
            .background(kind == .dark ? Theme.forest : (kind == .lime ? Theme.lime : Theme.mist), in: Capsule())
            .opacity(enabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Une pastille de choix : citron quand elle est choisie, grise sinon.
struct Chip: View {
    var title: String
    var icon: String? = nil
    var selected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.system(size: 12, weight: .bold)) }
                Text(title)
            }
            .font(.system(size: 13, weight: .bold))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .foregroundStyle(selected ? Theme.forest : Theme.gray)
            .background(selected ? Theme.lime : Theme.mist, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Deux choix côte à côte dans une pastille, comme « GIF / MP4 » sur le site.
struct PillToggle<Value: Hashable>: View {
    var options: [(value: Value, label: String)]
    @Binding var selection: Value

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                Button {
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(.system(size: 13, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .foregroundStyle(selection == option.value ? Theme.forest : Theme.gray)
                        .background(selection == option.value ? Theme.lime : Color.clear, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == option.value ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Theme.mist, in: Capsule())
    }
}

/// Le petit titre gris en capitales au-dessus d'un réglage.
struct FieldLabel: View {
    var text: String

    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(Theme.pale)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 6)
    }
}

/// Le damier qui montre la transparence d'un sticker.
struct Checkerboard: View {
    var cell: CGFloat = 10

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
            let columns = Int(ceil(size.width / cell)), rows = Int(ceil(size.height / cell))
            guard columns > 0, rows > 0 else { return }
            for row in 0..<rows {
                for column in 0..<columns where (row + column) % 2 == 0 {
                    let rect = CGRect(x: CGFloat(column) * cell, y: CGFloat(row) * cell, width: cell, height: cell)
                    context.fill(Path(rect), with: .color(Theme.mist))
                }
            }
        }
    }
}

// MARK: - Vignettes

enum ThumbCache {
    private static let cache = NSCache<NSString, UIImage>()

    static func image(_ id: String, files: LibraryFiles = .shared) -> UIImage? {
        if let hit = cache.object(forKey: id as NSString) { return hit }
        guard let image = UIImage(contentsOfFile: files.thumbURL(id).path) else { return nil }
        cache.setObject(image, forKey: id as NSString)
        return image
    }

    static func drop(_ id: String) {
        cache.removeObject(forKey: id as NSString)
    }
}

/// La vignette d'un GIF de la bibliothèque, qui remplit son cadre.
struct ThumbView: View {
    var id: String

    var body: some View {
        if let image = ThumbCache.image(id) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            // Fiche arrivée par iCloud : la vidéo n'est pas encore là.
            ZStack {
                Theme.mist
                Image(systemName: "icloud.and.arrow.down")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Theme.pale)
            }
        }
    }
}

/// Un sticker (GIF ou PNG) affiché d'après son fichier ; un GIF montre sa première image.
struct StickerThumb: View {
    var url: URL

    var body: some View {
        if let image = UIImage(contentsOfFile: url.path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        } else {
            Theme.mist
        }
    }
}
