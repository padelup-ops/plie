import Foundation

// Écrit les pages du site à partir des textes de l'appli (Tacot/LegalTexts.swift), pour qu'ils ne divergent jamais.
// Le français est à la racine ; les autres langues, avec les contacts de leur pays, dans /en, /de et /nl.
// Usage, depuis le dossier tacot :
//   swiftc -o /tmp/site Tacot/{Lang,Land,Words,Model,Catalog,Reader,Documents,Reliability,Rules,Law,LegalTexts,Proofs,Compare,Payment,Follow}.swift tools/site/main.swift && /tmp/site site

let folder = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "site")
Texts.load = { try? Data(contentsOf: URL(fileURLWithPath: "Tacot/Donnees/textes.\($0.rawValue).json")) }

let names: [LegalPage: String] = [.privacy: "confidentialite", .terms: "conditions", .notice: "mentions", .sources: "sources", .help: "aide"]
let editions: [(lang: Lang, land: Land, path: String, own: String)] = [(.fr, .fr, "/", "Français"), (.en, .gb, "/en/", "English"), (.de, .de, "/de/", "Deutsch"), (.nl, .be, "/nl/", "Nederlands")]

func html(_ s: String) -> String {
    s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: "\n", with: "<br>")
}
func block(_ b: LegalBlock) -> String {
    [b.title.map { "<h2>\(html($0))</h2>" }, b.text.map { "<p>\(html($0))</p>" }, b.link.map { "<p><a href=\"\($0)\">\(html(b.linkName ?? $0))</a></p>" }].compactMap { $0 }.joined(separator: "\n")
}

for e in editions {
    Lang.app = e.lang
    Land.home = e.land
    let out = folder.appendingPathComponent(String(e.path.dropFirst()))
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

    let colon = e.lang == .fr ? " : " : ": "

    func page(_ title: String, _ file: String, _ body: String) throws {
        let links = LegalPage.allCases.map { "<a href=\"\(e.path)\(names[$0]!).html\">\(html($0.title))</a>" }.joined(separator: "\n")
        let others = editions.filter { $0.lang != e.lang }.map { "<a hreflang=\"\($0.lang.rawValue)\" lang=\"\($0.lang.rawValue)\" href=\"\($0.path)\(file)\">\($0.own)</a>" }.joined(separator: "\n")
        try """
        <!doctype html>
        <html lang="\(e.lang.rawValue)"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>\(html(title))</title><meta name="description" content="\(html(tr("Tacot lit une annonce de voiture d'occasion et vous dit ce qui cloche.")))">
        <link rel="icon" href="/icon.png"><link rel="stylesheet" href="/site.css"></head><body>
        <header><a class="plaque" href="\(e.path)"><i></i>TACOT</a></header>
        <main>
        \(body)
        </main>
        <footer>
        \(links)
        \(others)
        </footer></body></html>

        """.write(to: out.appendingPathComponent(file.isEmpty ? "index.html" : file), atomically: true, encoding: .utf8)
    }

    for p in LegalPage.allCases {
        try page("Tacot" + colon + p.title.mid, names[p]! + ".html", "<h1>\(html(p.title))</h1>\n" + p.blocks(e.land).map(block).joined(separator: "\n"))
    }
    let mail = "<a href=\"mailto:\(Publisher.email)\">\(Publisher.email)</a>"
    try page("Tacot" + colon + tr("Cette annonce de voiture est-elle fiable ?").mid, "", """
    <h1>\(html(tr("Cette annonce de voiture est-elle fiable ?")))</h1>
    <p>\(html(tr("Faites une capture d'écran de l'annonce, où qu'elle soit. Tacot la lit sur votre iPhone et vous dit ce qui cloche, ce qu'il faut demander au vendeur, et laquelle de vos voitures tient le mieux la route.")))</p>
    <h2>\(html(tr("Assistance")))</h2>
    <p>\(html(tr("Une question, une erreur de lecture, une panne à corriger ? Écrivez à {0}.", "@@")).replacingOccurrences(of: "@@", with: mail))</p>
    <h2>\(html(tr("Tacot a mal lu une annonce")))</h2>
    <p>\(html(tr("Ouvrez l'annonce, touchez « Corriger », puis entrez la bonne valeur. Une capture plus nette aide aussi.")))</p>
    <h2>\(html(tr("Retrouver le Pass")))</h2>
    <p>\(html(tr("Dans Réglages, touchez « Restaurer un achat », avec le compte Apple qui a servi à l'achat.")))</p>
    """)
}

let missing = [("nom", Publisher.name), ("statut", Publisher.status), ("adresse", Publisher.address), ("téléphone", Publisher.phone), ("immatriculation", Publisher.registration), ("médiateur", Publisher.mediator)].filter { $0.1.isEmpty }.map(\.0)
print(missing.isEmpty ? "OK : site complet" : "À COMPLÉTER avant la mise en vente (Publisher, LegalTexts.swift) : " + missing.joined(separator: ", "))
