import SwiftUI
import StoreKit

// MARK: - Paywall

struct PaywallView: View {
    @Bindable var session: Session
    @Environment(\.dismiss) private var dismiss

    private struct Feature: Identifiable {
        let id: String
        let title: String
        let detail: String
    }

    private let features: [Feature] = [
        Feature(id: "clock.badge.checkmark", title: T("Longs différés (12 à 60 s)", "Long delays (12 to 60 s)"),
                detail: T("Pour les gestes qui durent : un enchaînement, une chorégraphie, un parcours.", "For moves that last: a routine, a choreography, a full run.")),
        Feature(id: "tortoise.fill", title: T("Boucle au ralenti", "Slow-motion loop"),
                detail: T("Les dernières secondes rejouées sans fin, à vitesse ×0,5 ou ×0,25.", "The last seconds replayed endlessly at ×0.5 or ×0.25.")),
        Feature(id: "pause.circle.fill", title: T("Pause et image par image", "Pause and frame by frame"),
                detail: T("Arrête l'image d'un bouton et promène-toi dans le geste, au doigt ou à la charnière.", "Stop the picture with one tap and move through the motion, by finger or by hinge.")),
        Feature(id: "square.and.arrow.down.fill", title: T("Garder un clip", "Keep a clip"),
                detail: T("Les dernières secondes enregistrées dans Photos, d'un seul geste.", "The last seconds saved to Photos in one tap.")),
        Feature(id: "arrow.up.left.and.arrow.down.right", title: T("Ultra grand-angle", "Ultra wide lens"),
                detail: T("Tout le corps dans le cadre, même dans une petite pièce.", "Your whole body in frame, even in a small room."))
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // Le titre, comme sur une étiquette : la marque en petit, « Pro » en grand.
                    Text("REWIND MIRROR")
                        .font(Face.label(13, weight: .bold))
                        .tracking(2)
                        .foregroundStyle(Tint.signal)
                    Text("Pro")
                        .font(Face.title(60))
                        .foregroundStyle(Tint.text)
                    Text(T("Un seul achat. Pas d'abonnement.", "One purchase. No subscription."))
                        .font(.system(.body))
                        .foregroundStyle(Tint.dim)
                        .padding(.top, 2)

                    // Ce que l'achat ouvre : une liste numérotée, sans fioritures.
                    VStack(spacing: 0) {
                        ForEach(features.indices, id: \.self) { index in
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Text(String(format: "%02d", index + 1))
                                    .font(Face.digits(13, weight: .semibold))
                                    .foregroundStyle(Tint.signal)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(features[index].title)
                                        .font(.system(.headline))
                                        .foregroundStyle(Tint.text)
                                    Text(features[index].detail)
                                        .font(.system(.subheadline))
                                        .foregroundStyle(Tint.dim)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 14)
                            .overlay(alignment: .top) {
                                Rectangle()
                                    .fill(Tint.line)
                                    .frame(height: 1)
                            }
                        }
                    }
                    .overlay(alignment: .bottom) {
                        Rectangle()
                            .fill(Tint.line)
                            .frame(height: 1)
                    }
                    .padding(.top, 26)

                    // Le bouton d'achat : le mot à gauche, le prix à droite.
                    Button {
                        Task { await session.shop.buy() }
                    } label: {
                        HStack(spacing: 10) {
                            if session.shop.isPurchasing {
                                ProgressView()
                                    .tint(Tint.ink)
                                    .frame(maxWidth: .infinity)
                            } else if session.shop.isPro {
                                Text(T("Déjà débloqué", "Already unlocked"))
                                    .font(.system(.headline))
                                Spacer(minLength: 0)
                            } else {
                                Text(T("Débloquer", "Unlock"))
                                    .font(.system(.headline))
                                Spacer(minLength: 8)
                                Text(session.shop.priceText)
                                    .font(Face.digits(17, weight: .semibold))
                            }
                        }
                        .foregroundStyle(Tint.ink)
                        .padding(.horizontal, 18)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Tint.signal))
                    }
                    .buttonStyle(.plain)
                    .disabled(session.shop.isPurchasing || session.shop.isPro)
                    .padding(.top, 26)

                    // Restaurer.
                    Button {
                        Task { await session.shop.restore() }
                    } label: {
                        Text(T("Restaurer les achats", "Restore purchases"))
                            .font(.system(.subheadline, weight: .medium))
                            .underline()
                            .foregroundStyle(Tint.text)
                            .frame(height: 44)
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)

                    // Message d'état.
                    if let msg = session.shop.message {
                        Text(msg)
                            .font(.system(.footnote, weight: .medium))
                            .foregroundStyle(Tint.signal)
                            .padding(.top, 4)
                            .transition(.opacity)
                    }

                    Text(T("Sans abonnement, sans publicité, sans suivi. Tout se passe sur ton téléphone.", "No subscription, no ads, no tracking. Everything happens on your phone."))
                        .font(.system(.footnote))
                        .foregroundStyle(Tint.dim)
                        .padding(.top, 14)
                }
                .padding(.horizontal, 24)
                .padding(.top, 4)
                .padding(.bottom, 30)
                .frame(maxWidth: 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            // Écran extérieur du Duo : l'objectif dans le coin décale toute la feuille ; on reprend la largeur entière.
            .ignoresSafeArea(.container, edges: session.hasHinge && session.posture == .single ? .horizontal : [])
            .background(Tint.ink.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("Fermer", "Close")) { dismiss() }
                        .foregroundStyle(Tint.signal)
                }
            }
        }
        .presentationDetents([.large])
    }
}

// MARK: - Réglages

struct SettingsView: View {
    @Bindable var session: Session
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                // Écran extérieur (Duo seulement).
                if session.hasHinge {
                    Section {
                        Toggle(isOn: $session.outerEnabled) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(T("Écran extérieur", "Outer screen"))
                                    .font(.system(.body, weight: .semibold))
                                Text(T("Duo ouvert : l'écran extérieur montre son reflet à la personne filmée par les caméras arrière.", "Duo open: the outer screen shows the replay to the person filmed by the rear cameras."))
                                    .font(.system(.footnote, weight: .medium))
                                    .foregroundStyle(Tint.dim)
                            }
                        }
                        .tint(Tint.signal)

                        Toggle(isOn: Binding(get: { session.wheelOn }, set: { session.setWheel($0) })) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(T("Molette temporelle", "Time wheel"))
                                    .font(.system(.body, weight: .semibold))
                                Text(T("Plie le téléphone : l'image remonte le temps, jusqu'à 10 secondes avant ton reflet. Déplie-le : tu reviens au miroir.", "Fold the phone: the picture goes back in time, up to 10 seconds before your replay. Unfold it: back to the mirror."))
                                    .font(.system(.footnote, weight: .medium))
                                    .foregroundStyle(Tint.dim)
                            }
                        }
                        .tint(Tint.signal)
                    } header: {
                        Text("IPHONE DUO")
                    }
                }

                // Affichage.
                Section {
                    Toggle(T("Remplir l'écran", "Fill screen"), isOn: Binding(
                        get: { session.fill },
                        set: { session.setFill($0) }
                    ))
                    .tint(Tint.signal)

                    Toggle(T("Grille", "Grid"), isOn: Binding(
                        get: { session.showGrid },
                        set: { session.setGrid($0) }
                    ))
                    .tint(Tint.signal)
                } header: {
                    Text(T("AFFICHAGE", "DISPLAY"))
                }

                // Mode d'emploi.
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        postureRow(icon: "iphone", title: T("iPhone, ou Duo fermé", "iPhone, or Duo closed"), desc: T("Cale le téléphone, fais ton geste, puis regarde l'écran : il te le rejoue quelques secondes plus tard.", "Prop the phone up, do your move, then look at the screen: it plays it back a few seconds later."))
                        postureRow(icon: "laptopcomputer", title: T("Duo à moitié plié", "Duo half folded"), desc: T("Posé comme un petit ordinateur, il tient debout tout seul : ton reflet sur la moitié relevée, les commandes sur la moitié à plat.", "Standing like a tiny laptop, no tripod needed: your replay on the upright half, the controls on the flat half."))
                        postureRow(icon: "rectangle.on.rectangle", title: T("Duo ouvert", "Duo open"), desc: T("Les caméras arrière filment, l'écran extérieur montre son reflet à la personne filmée ; toi, tu gardes le direct et les commandes à l'intérieur.", "The rear cameras film, the outer screen shows the replay to the person filmed; you keep the live view and the controls inside."))
                    }
                    .padding(.vertical, 8)

                    Button {
                        session.replayIntro()
                    } label: {
                        Label(T("Revoir la présentation", "Replay the introduction"), systemImage: "play.rectangle")
                    }
                    .foregroundStyle(Tint.text)
                } header: {
                    Text(T("TROIS FAÇONS DE S'EN SERVIR", "THREE WAYS TO USE IT"))
                }

                // Achats.
                Section {
                    Button {
                        Task { await session.shop.restore() }
                    } label: {
                        Label(T("Restaurer les achats", "Restore purchases"), systemImage: "arrow.clockwise")
                    }
                    .foregroundStyle(Tint.text)

                    if session.shop.isPro {
                        Label(T("Rewind Mirror Pro est débloqué", "Rewind Mirror Pro is unlocked"), systemImage: "checkmark.seal.fill")
                            .foregroundStyle(Tint.signal)
                    }
                } header: {
                    Text(T("ACHATS", "PURCHASES"))
                }

                // Confidentialité.
                Section {
                    Text(T("Rien n'est envoyé : les images restent dans la mémoire du téléphone et s'effacent toutes seules.", "Nothing is uploaded: frames stay in the phone's memory and erase themselves."))
                        .font(.system(.footnote, weight: .medium))
                        .foregroundStyle(Tint.dim)
                } header: {
                    Text(T("CONFIDENTIALITÉ", "PRIVACY"))
                }
            }
            .scrollContentBackground(.hidden)
            // Écran extérieur du Duo : l'objectif dans le coin décale toute la feuille ; on reprend la largeur entière.
            .ignoresSafeArea(.container, edges: session.hasHinge && session.posture == .single ? .horizontal : [])
            .background(Tint.ink.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(T("Fermer", "Close")) { dismiss() }
                        .foregroundStyle(Tint.signal)
                }
            }
            .navigationTitle(T("Réglages", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
    }

    private func postureRow(icon: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(.title3, weight: .semibold))
                .foregroundStyle(Tint.signal)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(.subheadline, weight: .bold))
                    .foregroundStyle(Tint.text)
                Text(desc)
                    .font(.system(.footnote, weight: .medium))
                    .foregroundStyle(Tint.dim)
            }
        }
    }
}