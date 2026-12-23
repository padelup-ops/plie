import SwiftUI

// MARK: - Fireplace+
//
// La carte de l'achat : ce qu'il apporte, son prix, et de quoi le retrouver sur un autre appareil. Elle s'ouvre
// par le bouton Noël ou par une veille longue, se pose en bas de l'écran (sur le volet couché du Duo) et laisse
// le feu visible au-dessus. Ouverte par le bouton Noël, elle montre le décor derrière elle, le temps de choisir.

struct PlusCard: View {
    @Environment(Hearth.self) private var hearth
    @Environment(Shop.self) private var shop
    let insets: EdgeInsets

    private static let bone = Color(red: 0.98, green: 0.94, blue: 0.89)

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Fireplace+")
                        .font(.system(size: 28, weight: .regular, design: .serif))
                        .foregroundStyle(Self.bone)
                    Spacer()
                    Button { hearth.setPlus(false) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(Self.bone.opacity(0.6))
                            .frame(width: 30, height: 30)
                            .background(Color.white.opacity(0.08), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(T("Fermer", "Close"))
                }
                Text(T("Un seul achat, pour toujours. Pas d'abonnement.", "One purchase, forever. No subscription."))
                    .font(.system(size: 14, weight: .regular, design: .serif))
                    .foregroundStyle(Self.bone.opacity(0.6))
                    .padding(.top, 4)
                    .padding(.bottom, 16)

                line("gift.fill", T("Le décor de Noël", "The Christmas décor"),
                     T("Guirlande lumineuse, cadeaux, bonnet pour le chat, et une boîte à musique.", "Fairy lights, presents, a hat for the cat, and a music box."))
                line("moon.zzz.fill", T("Les veilles longues", "Long sleep timers"),
                     T("30 minutes, 1 heure ou 2 heures avant les braises.", "30 minutes, 1 hour or 2 hours before the embers."))
                line("sparkles", T("Les ambiances à venir", "The ambiences to come"),
                     T("Elles s'ajouteront ici, sans rien repayer.", "They will be added here, at no extra cost."))

                if shop.owned {
                    Text(T("Merci ! Fireplace+ est à vous.", "Thank you! Fireplace+ is yours."))
                        .font(.system(size: 16, weight: .medium, design: .serif))
                        .foregroundStyle(CoverView.ember)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 18)
                } else {
                    Button { Task { await shop.buy() } } label: {
                        HStack(spacing: 8) {
                            if shop.working { ProgressView().tint(.black) }
                            Text(T("Débloquer · \(shop.price)", "Unlock · \(shop.price)"))
                                .font(.system(size: 17, weight: .semibold, design: .rounded))
                        }
                        .foregroundStyle(Color(red: 0.12, green: 0.05, blue: 0.02))
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(CoverView.ember, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(shop.working)
                    .padding(.top, 18)

                    Button { Task { await shop.restore() } } label: {
                        Text(T("Restaurer mes achats", "Restore purchases"))
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(Self.bone.opacity(0.62))
                            .frame(maxWidth: .infinity)
                            .frame(height: 38)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(shop.working)
                    .padding(.top, 4)
                }
                if let message = shop.message {
                    Text(message)
                        .font(.system(size: 13, weight: .regular, design: .serif))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Self.bone.opacity(0.75))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                }
            }
            .padding(22)
            .frame(maxWidth: 440)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(.white.opacity(0.10)))
            .environment(\.colorScheme, .dark)
            .padding(.horizontal, 16)
            .padding(.bottom, max(18, insets.bottom + 8))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { shop.message = nil }
    }

    private func line(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(CoverView.ember)
                .frame(width: 26, height: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                    .foregroundStyle(Self.bone)
                Text(detail)
                    .font(.system(size: 14, weight: .regular, design: .serif))
                    .foregroundStyle(Self.bone.opacity(0.62))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 7)
    }
}
