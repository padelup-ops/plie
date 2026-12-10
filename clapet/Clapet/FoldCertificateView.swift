import SwiftUI

/// Le certificat lui-même : une page A5 blanche (lisible imprimée, en photo dans une annonce ou en PDF), toujours dans
/// les mêmes couleurs, quel que soit le thème.
struct FoldCertificateCard: View {
    let cert: FoldCertificate

    static let size = CGSize(width: 420, height: 595)
    private let ink = Color(red: 0.08, green: 0.1, blue: 0.1)
    private let accent = Color(red: 0.2, green: 0.62, blue: 0.55)

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Fold certificate")
                        .font(.system(size: 26, weight: .bold))
                    Text("iPhone Duo hinge")
                        .font(.system(size: 15))
                        .foregroundStyle(ink.opacity(0.6))
                }
            }
            Spacer(minLength: 20)
            Text(cert.folds, format: .number)
                .font(.system(size: 76, weight: .light))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("folds on this hinge")
                .font(.system(size: 18))
                .foregroundStyle(ink.opacity(0.7))
            Spacer(minLength: 20)
            VStack(spacing: 11) {
                if let since = cert.since {
                    row(Text("Counting since"), Text(since, format: .dateTime.day().month(.wide).year()))
                    row(Text("Days counted"), Text(cert.days, format: .number))
                    row(Text("Average"), Text("\(Int(cert.perDay.rounded())) a day"))
                }
                row(Text("Durability test"), Text("\(cert.benchmarkShare.formatted(.percent.precision(.fractionLength(0...1)))) of \(FoldCertificate.benchmark.formatted()) folds"))
                if let date = cert.checkupDate, let level = cert.checkupLevel {
                    row(Text("Last hinge check-up"), Text(date, format: .dateTime.day().month().year()) + Text(verbatim: " · ") + levelText(level))
                }
            }
            Spacer(minLength: 16)
            VStack(alignment: .leading, spacing: 6) {
                Text("A public durability test folded this phone 100,000 times without a failure.")
                if cert.handEdited {
                    Text("Includes counts entered by hand.")
                        .fontWeight(.semibold)
                }
                Text("Counted by the Foldly app on this phone. This is not a document from the manufacturer.")
            }
            .font(.system(size: 11))
            .foregroundStyle(ink.opacity(0.6))
            .fixedSize(horizontal: false, vertical: true)
            Divider().overlay(ink.opacity(0.15)).padding(.vertical, 12)
            HStack {
                Text("Issued on \(cert.issued.formatted(date: .long, time: .omitted))")
                Spacer()
                Text(verbatim: "Foldly")
                    .fontWeight(.semibold)
                    .foregroundStyle(accent)
            }
            .font(.system(size: 12))
            .foregroundStyle(ink.opacity(0.7))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 34)
        .padding(.vertical, 36)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.white)
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(accent.opacity(0.4), lineWidth: 2)
                .padding(12)
        )
        .environment(\.colorScheme, .light)
    }

    private func row(_ label: Text, _ value: Text) -> some View {
        HStack(alignment: .firstTextBaseline) {
            label.foregroundStyle(ink.opacity(0.6))
            Spacer(minLength: 12)
            value.fontWeight(.semibold).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 15))
    }

    private func levelText(_ level: HingeCheckup.Level) -> Text {
        switch level {
        case .reference: return Text("First check-up")
        case .same: return Text("Same as before")
        case .slight: return Text("Slight change")
        case .changed: return Text("Changed: keep an eye on it")
        }
    }
}

/// Vendre son Duo : le certificat à joindre à l'annonce, en image ou en PDF (Foldly+).
struct FoldCertificateView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ClapetModel.self) private var model
    @Environment(ClapetStore.self) private var store
    @State private var png: URL?
    @State private var pdf: URL?
    @State private var showPlus = false

    private var cert: FoldCertificate { FoldCertificate(stats: model.stats, checkups: HingeCheckup.load()) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Text("Selling your Duo? Add this certificate to your listing: the buyer sees how much the hinge was used.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Color.clear
                        .aspectRatio(FoldCertificateCard.size.width / FoldCertificateCard.size.height, contentMode: .fit)
                        .overlay(alignment: .topLeading) {
                            GeometryReader { g in
                                FoldCertificateCard(cert: cert)
                                    .scaleEffect(g.size.width / FoldCertificateCard.size.width, anchor: .topLeading)
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .shadow(color: .black.opacity(0.15), radius: 10, y: 4)
                    if store.hasPlus {
                        if let png {
                            ShareLink(item: png) { shareLabel(Text("Share as an image"), "photo") }
                        }
                        if let pdf {
                            ShareLink(item: pdf) { shareLabel(Text("Share as a PDF"), "doc.richtext") }
                        }
                    } else {
                        Button { showPlus = true } label: { shareLabel(Text("Unlock with Foldly+"), "lock.open.fill") }
                        Text("The fold certificate is part of Foldly+.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    if model.stats.duoSince == nil {
                        Text("Bought a new Duo? Tap “I have a new iPhone Duo” in Settings so the certificate only counts its hinge.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(18)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .background(Color.dfBackground.ignoresSafeArea())
            .navigationTitle(Text("Fold certificate"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done") }
                }
            }
            .task { render() }
        }
        .tint(.dfAccent)
        .sheet(isPresented: $showPlus) { PlusView().environment(model).environment(store) }
    }

    private func shareLabel(_ title: Text, _ symbol: String) -> some View {
        Label { title } icon: { Image(systemName: symbol) }
            .font(.system(.headline, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.dfCard))
    }

    /// L'image (PNG) et le PDF, dans le dossier temporaire, prêts à partager.
    @MainActor
    private func render() {
        let dir = FileManager.default.temporaryDirectory
        let card = FoldCertificateCard(cert: cert)
        let image = ImageRenderer(content: card)
        image.scale = 3
        if let data = image.uiImage?.pngData() {
            let url = dir.appendingPathComponent("Foldly-certificate.png")
            if (try? data.write(to: url)) != nil { png = url }
        }
        let url = dir.appendingPathComponent("Foldly-certificate.pdf")
        var made = false
        ImageRenderer(content: card).render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil)
            draw(ctx)
            ctx.endPDFPage()
            ctx.closePDF()
            made = true
        }
        if made { pdf = url }
    }
}
