import Foundation

// Écrit les pages du site à partir des textes de l'appli (Tacot/LegalTexts.swift), pour qu'ils ne divergent jamais.
// Usage, depuis le dossier tacot : swiftc -o /tmp/site Tacot/LegalTexts.swift Tacot/Law.swift tools/site/main.swift && /tmp/site site

let folder = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "site")
let names: [LegalPage: String] = [.privacy: "confidentialite", .terms: "conditions", .notice: "mentions", .sources: "sources", .help: "aide"]
func html(_ s: String) -> String {
    s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: "\n", with: "<br>")
}
func page(_ title: String, _ body: String) -> String {
    let links = LegalPage.allCases.map { "<a href=\"/\(names[$0]!).html\">\(html($0.title))</a>" }.joined(separator: "\n")
    return """
    <!doctype html>
    <html lang="fr"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
    <title>\(html(title))</title><meta name="description" content="Tacot lit une annonce de voiture d'occasion et vous dit ce qui cloche.">
    <link rel="icon" href="/icon.png"><link rel="stylesheet" href="/site.css"></head><body>
    <header><a class="plaque" href="/"><i></i>TACOT</a></header>
    <main>
    \(body)
    </main>
    <footer>
    \(links)
    </footer></body></html>

    """
}
func block(_ b: LegalBlock) -> String {
    [b.title.map { "<h2>\(html($0))</h2>" }, b.text.map { "<p>\(html($0))</p>" }, b.link.map { "<p><a href=\"\($0)\">\(html(b.linkName ?? $0))</a></p>" }].compactMap { $0 }.joined(separator: "\n")
}
for p in LegalPage.allCases {
    try page("Tacot : \(p.title.lowercased())", "<h1>\(html(p.title))</h1>\n" + p.blocks.map(block).joined(separator: "\n"))
        .write(to: folder.appendingPathComponent(names[p]! + ".html"), atomically: true, encoding: .utf8)
}
try page("Tacot : cette annonce de voiture est-elle fiable ?", """
<h1>Cette annonce de voiture est-elle fiable ?</h1>
<p>Faites une capture d'écran de l'annonce, où qu'elle soit. Tacot la lit sur votre iPhone et vous dit ce qui cloche, ce qu'il faut demander au vendeur, et laquelle de vos voitures tient le mieux la route.</p>
<h2>Assistance</h2>
<p>Une question, une erreur de lecture, une panne à corriger ? Écrivez à <a href="mailto:\(Publisher.email)">\(Publisher.email)</a>.</p>
<h2>Tacot a mal lu une annonce</h2>
<p>Ouvrez l'annonce, touchez « Corriger », puis entrez la bonne valeur. Une capture plus nette aide aussi.</p>
<h2>Retrouver le Pass</h2>
<p>Dans Réglages, touchez « Restaurer un achat », avec le compte Apple qui a servi à l'achat.</p>
""").write(to: folder.appendingPathComponent("index.html"), atomically: true, encoding: .utf8)

let missing = [("nom", Publisher.name), ("statut", Publisher.status), ("adresse", Publisher.address), ("téléphone", Publisher.phone), ("immatriculation", Publisher.registration), ("médiateur", Publisher.mediator)].filter { $0.1.isEmpty }.map(\.0)
print(missing.isEmpty ? "OK : site complet" : "À COMPLÉTER avant la mise en vente (Publisher, LegalTexts.swift) : " + missing.joined(separator: ", "))
