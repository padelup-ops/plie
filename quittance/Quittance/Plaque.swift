import QuittanceEngine
import SwiftUI

/// La plaque émaillée du logement : son numéro dans la rue, ou une clé quand l'adresse n'en a pas.
struct Plaque: View {
    let address: Address
    @ScaledMetric(relativeTo: .title2) private var scaledHeight: CGFloat = 46
    private var height: CGFloat { min(scaledHeight, 68) }

    var body: some View {
        ZStack {
            if let number = address.streetNumber {
                Text(number).font(.plate(size: height * 0.58))
            } else {
                Image(systemName: "key.fill").font(.system(size: height * 0.4, weight: .bold))
            }
        }
        .foregroundStyle(.white)
        .lineLimit(1)
        .padding(.horizontal, height * 0.34)
        .frame(minWidth: height * 1.35, minHeight: height, maxHeight: height)
        .background {
            let shape = RoundedRectangle(cornerRadius: height * 0.16)
            shape.fill(Theme.enamel)
                .overlay { shape.inset(by: height * 0.065).stroke(.white, lineWidth: height * 0.035) }
                .overlay {
                    // Les deux vis qui tiennent la plaque au mur.
                    HStack { Circle().frame(width: height * 0.08); Spacer(); Circle().frame(width: height * 0.08) }
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.horizontal, height * 0.15)
                }
        }
        .fixedSize()
        .accessibilityHidden(true)
    }
}
