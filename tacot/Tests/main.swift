import Foundation

// Essais du cœur de Tacot, sans écran : swiftc Tacot/{Model,Catalog,Reader,Documents,Reliability,Rules,Law,Proofs,Compare,Company,Samples,Payment,Follow,Archive,Dossier}.swift Tests/main.swift
// Dernière ligne : « OK : n essais » ou « ÉCHEC ». Toutes les annonces sont inventées.

var count = 0, failures = 0
func check(_ ok: Bool, _ what: String) {
    count += 1
    if !ok { failures += 1; print("ÉCHEC : \(what)") }
}
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) { check(a == b, "\(what) : \(a) au lieu de \(b)") }

let today = ISO8601DateFormatter().date(from: "2026-12-31T12:00:00Z")!
func read(_ lines: String...) -> Listing { Reader.read(lines, today: today) }
let folder = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Tacot/Donnees"
let knowledge = try Knowledge(reliability: Data(contentsOf: URL(fileURLWithPath: folder + "/fiabilite.json")), faults: Data(contentsOf: URL(fileURLWithPath: folder + "/pannes.json")))
func report(_ ad: Listing, _ others: [Listing] = []) -> Report { Rules.report(ad, others: others, knowledge: knowledge, today: today) }
extension Report {
    func finding(_ id: String) -> Finding? { findings.first { $0.id == id } }
}

// MARK: Lecture des nombres
same(read("Prix : 4 000 €").price, 4000, "prix avec espace")
same(read("PRIX:5600€").price, 5600, "prix collé")
same(read("12.490 €").price, 12490, "prix avec point")
same(read("12\u{202F}490\u{00A0}€").price, 12490, "prix avec espace fine")
same(read("12490 euros").price, 12490, "prix en euros")
same(read("Prix 8500").price, 8500, "prix sans symbole")
same(read("199 €/mois").price, nil, "une mensualité n'est pas un prix")
same(read("Frais de dossier 390 €").price, nil, "des frais ne sont pas un prix")
same(read("Acompte 500 €").price, nil, "un acompte n'est pas un prix")
same(read("Acompte 500 €").deposits.first?.value, 500, "acompte")
same(read("Acompte à partir de 799 €").deposits.first?.value, 799, "acompte à partir de")
same(read("Réservation : 300€").deposits.first?.value, 300, "réservation")
same(read("156.000KM✅").km, 156000, "km collé avec point")
same(read("90 000 kms").km, 90000, "kms")
same(read("120 mille km").km, 120000, "mille km")
same(read("Rue des Lilas · 10,7 km").km, nil, "une distance n'est pas un kilométrage")
same(read("à 25 km de Lille").km, nil, "une petite distance non plus")
same(read("Kilométrage : 143200").km, 143200, "kilométrage sans unité")
same(read("143 200 km").price, nil, "un kilométrage n'est pas un prix")

// MARK: Année
same(read("Année : 2016").year, 2016, "année")
same(read("Mise en circulation 05/2015").year, 2015, "mise en circulation")
same(read("Mise en circulation : 12/05/2015").year, 2015, "date complète")
same(read("NISSAN QASHQAI 2018🚨").year, 2018, "année isolée")
same(read("Peugeot 2008", "2017").year, 2017, "2008 est un modèle, pas une année")
same(read("Clio 2015", "contrôle 2025").year, nil, "deux années isolées : on ne choisit pas")

// MARK: Marque et modèle
for (text, name) in [("FIAT 500X – AUTOMATIQUE", "Fiat 500X"), ("Fiat 500 lounge", "Fiat 500"), ("Fiat 500L", "Fiat 500L"), ("#NissanQashqai", "Nissan Qashqai"),
                     ("Peugeot 3008 GT Line", "Peugeot 3008"), ("Peugeot 308 SW", "Peugeot 308"), ("Citroën C3 Aircross", "Citroën C3 Aircross"), ("Citroën C3", "Citroën C3"),
                     ("BMW 118d", "BMW Série 1"), ("Mercedes A 180", "Mercedes Classe A"), ("Golf 7 Volkswagen", "Volkswagen Golf"), ("VW Polo", "Volkswagen Polo"),
                     ("Mégane 3 estate", "Renault Mégane"), ("Toyota C-HR", "Toyota C-HR"), ("DS3 Crossback DS", "DS DS 3"), ("Mini Cooper", "Mini Cooper / One"),
                     ("Quashqai 2015", "Nissan Qashqai"), ("Ford Focus", "Ford Focus"), ("Tesla Model 3", "Tesla Model 3"), ("Vends table basse", "Voiture à identifier")] {
    same(read(text).carName, name, "« \(text) »")
}
same(read("Prix 5008 €", "Peugeot 208").model, "208", "un prix n'est pas un modèle")

// MARK: Carburant et boîte
same(read("1.6 BlueHDi 120").fuel, .diesel, "BlueHDi")
same(read("1.2 PureTech").fuel, .essence, "PureTech")
same(read("Hybride essence").fuel, .hybride, "hybride essence")
same(read("VW Golf", "Hybrid (Benzin/Elektro)", "9.500 €", "EZ 03/2018").fuel, .hybride, "hybride essence et électrique sur une ligne")
same(read("Dacia Sandero", "Essence / GPL").fuel, .gpl, "une voiture au GPL roule aussi à l'essence")
same(Set(read("Renault Captur", "Essence", "Moteur diesel").fuels.map(\.value)).count, 2, "essence et diesel se contredisent toujours")
same(read("Vitres électriques").fuel, nil, "des vitres électriques ne font pas une électrique")
same(read("Énergie : Électrique").fuel, .electrique, "électrique")
same(read("Climatisation automatique").gearbox, nil, "une clim automatique n'est pas une boîte")
same(read("BVA6").gearbox, .automatique, "BVA6")
same(read("BVM6").gearbox, .manuelle, "BVM6")
same(read("Peugeot 208 1.2 PureTech 82 ch").trim, "1.2 puretech 82 ch", "motorisation")

// MARK: Garantie, tournures, vendeur
same(read("GARANTIE 7MOIS🔥").warranties.first?.value, 7, "garantie collée")
same(read("Garantie 1 an").warranties.first?.value, 12, "garantie en années")
check(read("Paiement en tranches de", "2-6fois acceptable").hasClue(.installments), "plusieurs fois")
check(read("Contactez-nous en message privé").hasClue(.onlyMessages), "message privé")
check(read("CT OK").hasClue(.inspection), "CT OK")
check(read("vendu sans CT").hasClue(.noInspection), "sans CT")
check(read("Contrôle technique à faire").hasClue(.noInspection), "CT à faire")
check(read("Vendu en l'état").hasClue(.asIs), "en l'état")
check(read("Factures et carnet à jour").hasClue(.invoices), "factures")
same(read("AUTO EXEMPLE 🇫🇷 · Il y a 3 j").seller, "AUTO EXEMPLE", "nom du compte")
same(read("Vendeur particulier").sellerKind, .particulier, "particulier")
same(read("Vendeur particulier").seller, nil, "« particulier » n'est pas un nom")
same(read("Entretenue par mon garage, je vends ma voiture").sellerKind, .particulier, "un garage cité ne fait pas un vendeur pro")
same(read("Peugeot 208", "Garantie 6 mois").sellerKind, .pro, "une garantie en mois vient d'un pro")
same(read("Peugeot 208", "9 000 €", "80 000 km", "Annonces similaires", "7 500 €", "120 000 km").prices.count, 1, "les annonces similaires sont ignorées")
same(read("SIRET 732 829 320 00074").siren, "732829320", "SIREN")
same(read("Plaque AB-123-CD").plate, "AB-123-CD", "plaque")

// MARK: L'annonce qui se contredit
let samples = Samples.listings(.fr, today: today)
let captur = report(samples[0], samples)
same(captur.listing.carName, "Renault Captur", "exemple 1")
same(captur.verdict, .stop, "exemple 1 : ne payez rien")
for id in ["carburant", "km", "garantie-double", "acompte", "prix", "plusieurs-fois", "siret", "messages"] { check(captur.finding(id) != nil, "exemple 1 : \(id)") }
same(captur.finding("prix")?.level, .alert, "57 % sous le marché")
same(captur.listing.fuel, nil, "deux carburants : on ne tranche pas")
same(captur.reliability.count, 2, "deux carburants : deux lignes de fiabilité")
var fixed = samples[0]
fixed.fixedFuel = .essence
fixed.fixedKm = 82_000
check(report(fixed).finding("carburant") == nil && report(fixed).finding("km") == nil, "corriger à la main lève la contradiction")

// MARK: Une annonce saine
let yaris = report(samples[2], samples)
same(yaris.verdict, .fine, "exemple 3 : rien d'alarmant")
same(yaris.alerts, 0, "exemple 3 : aucune alerte")
check(yaris.finding("factures")?.level == .good, "exemple 3 : entretien annoncé")
check(yaris.finding("ct") == nil, "exemple 3 : le CT est mentionné")

// MARK: Le prix
var priced = read("Dacia Sandero 2016", "Essence", "80 000 km", "7 000 €", "CT OK")
check(report(priced).finding("prix")?.level == .info, "sans comparables, pas de jugement sur le prix")
priced.comparables = [(priced.price ?? 0) * 2, (priced.price ?? 0) * 3]
check(report(priced).finding("prix")?.level == .alert, "deux prix, dont le plus bas vaut le double : alerte")
priced.comparables = [(priced.price ?? 0) * 11 / 10]
check(report(priced).finding("prix")?.level == .info, "un seul prix proche : pas de jugement")
priced.comparables = [7_200, 6_900, 7_400]
same(report(priced).finding("prix")?.level, .good, "prix dans le marché")
priced.comparables = [8_900, 9_100, 9_400]
same(report(priced).finding("prix")?.level, .caution, "prix un peu bas")
priced.comparables = [5_000, 5_200, 5_400]
same(report(priced).finding("prix")?.level, .info, "prix haut")
same(Rules.median([3, 1, 2]), 2, "médiane impaire")
same(Rules.median([1, 2, 3, 10]), 2, "médiane paire")
same(PriceReader.read(["Peugeot 3008", "13 490 €", "245 €/mois", "2017 · 135 000 km", "12 775 €", "Livraison 199 €"]), [13490, 12775], "prix d'une page de résultats")

// MARK: Le vendeur
var a = read("AUTO EXEMPLE · Il y a 1 j", "Peugeot 208 2016", "Acompte 500 €"), b = read("Auto Exemple · Il y a 3 j", "Renault Clio 2017", "Acompte 600 €")
check(report(a, [a, b]).finding("meme-vendeur") != nil, "même vendeur, même acompte")
check(report(a, [a]).finding("meme-vendeur") == nil, "une annonce n'est pas son propre double")
b.seller = "Autre"
check(report(a, [a, b]).finding("meme-vendeur") == nil, "vendeurs différents")

// MARK: Les documents
let ct = DocumentReader.read(Samples.inspection(.fr), today: today)
same(ct.kind, .inspection, "contrôle technique reconnu")
same(ct.topKm, 131_450, "kilométrage du contrôle")
same(ct.latest, Day(2026, 2, 14), "date du contrôle")
same(ct.plate, "AB-123-CD", "plaque du contrôle")
check(!ct.major && !ct.critical, "« néant » n'est pas une défaillance")
var proved = samples[0]
proved.proofs["ct"] = ProofRecord(state: .received, facts: ct)
let checked = report(proved)
same(checked.finding("doc-km")?.level, .alert, "le document dépasse l'annonce")
check(checked.finding("doc-ct-date") != nil, "contrôle de plus de 6 mois")
check(checked.finding("ct") == nil, "contrôle reçu : plus à demander")
let bad = DocumentReader.read(["CONTRÔLE TECHNIQUE", "Défaillances majeures : 2", "5.2.3 Pneumatiques"], today: today)
check(bad.major && !bad.critical, "défaillance majeure")
let history = DocumentReader.read(["HistoVec", "12/03/2020 61 000 km", "10/03/2022 98 500 km", "02/03/2024 74 200 km"], today: today)
same(history.kind, .histovec, "HistoVec reconnu")
same(history.readings.count, 3, "trois relevés")
var falling = read("Renault Clio 2016", "74 900 km")
falling.proofs["histovec"] = ProofRecord(state: .received, facts: history)
check(report(falling).finding("doc-baisse") != nil, "un kilométrage qui baisse")
let bill = DocumentReader.read(["FACTURE N° 2231", "Le 04/06/2023", "Kit de distribution + pompe à eau", "Compteur : 88 120 km", "Total TTC 742,10 €"], today: today)
same(bill.kind, .invoice, "facture reconnue")
check(bill.works.contains("courroie ou kit de distribution") && bill.works.contains("pompe à eau"), "travaux lus")
same(bill.readings, [Reading(day: Day(2023, 6, 4), km: 88_120)], "relevé daté")
same(DocumentReader.read(["VF31234567A123456"], today: today).vin, "VF31234567A123456", "numéro de série")
var two = read("Peugeot 208", "AB-123-CD")
two.proofs["carte-grise"] = ProofRecord(state: .received, facts: DocumentReader.read(["Certificat d'immatriculation", "EF-456-GH"], today: today))
check(report(two).finding("doc-plaque") != nil, "deux plaques")
same(Day(2026, 8, 31).adding(months: 6), Day(2027, 2, 28), "six mois plus tard")

// MARK: Les preuves et le message
let asked = captur.proofs.map(\.id)
for id in ["siret", "histovec", "ct", "carte-grise", "factures", "compteur", "video", "contrat-garantie", "credit"] { check(asked.contains(id), "preuve demandée : \(id)") }
let text = Proofs.message(captur.listing, captur.faults, today: today)
check(text.contains("Est-elle essence ou diesel ?"), "le message pose la question du carburant")
check(text.contains("Je ne verse pas d'acompte"), "le message refuse l'acompte")
check(!Proofs.message(proved, checked.faults, today: today).contains("dernier contrôle technique"), "une preuve reçue n'est plus demandée")
check(!yaris.proofs.contains { $0.id == "siret" }, "pas de SIRET pour un particulier")
var refused = samples[1]
refused.proofs["ct"] = ProofRecord(state: .refused)
refused.proofs["histovec"] = ProofRecord(state: .refused)
same(report(refused).finding("refus")?.level, .alert, "deux refus")

// MARK: La comparaison
let ranking = Compare.rank(samples.map { report($0, samples) })
same(ranking.best, samples[2].id, "la Yaris passe devant")
same(ranking.reports.last?.listing.id, samples[0].id, "le Captur est dernier")
let none = Compare.rank([captur, report(samples[0])])
same(none.best, nil, "aucune des deux")
same(none.title, "Aucune des deux", "Tacot sait dire non")
same(Compare.rank([yaris]).best, nil, "une seule voiture ne se compare pas")
let twin = Compare.rank([yaris, yaris])
same(twin.best, nil, "deux annonces identiques : pas de gagnante")

// MARK: Fiabilité
check(knowledge.tests > 20_000_000, "contrôles chargés")
check(knowledge.modelCount > 130, "modèles chargés")
let row = knowledge.reliability(read("Volkswagen Golf 2015", "Diesel")).first
check(row != nil && row!.level == .better && row!.tests > 10_000, "Golf diesel 2015 : mieux que la moyenne")
same(knowledge.reliability(read("Toyota Yaris 2016", "Hybride")).first?.fuel, .hybride, "Yaris hybride présente")
check(knowledge.reliability(read("Toyota Yaris")).isEmpty, "pas d'année, pas de chiffre")
check(knowledge.reliability(read("Tesla Model 3 2020")).isEmpty, "modèle absent : pas de chiffre inventé")
for r in Catalog.models where Catalog.makes[r.make] == nil { check(false, "marque inconnue : \(r.make)") }

// MARK: Pannes connues
check(!knowledge.faults.isEmpty, "pannes chargées")
for f in knowledge.faults {
    check(f.sources.count >= 2 && f.sources.allSatisfy { $0.url.hasPrefix("https://") }, "\(f.id) : au moins deux sources")
    check(["elevee", "moyenne", "faible"].contains(f.gravite) && ["moteur", "boite"].contains(f.type), "\(f.id) : gravité et type")
    for u in f.applications { for m in u.modeles { check(Catalog.models.contains { $0.make == u.marque && $0.name == m }, "\(f.id) : \(u.marque) \(m) inconnu du catalogue") } }
    check(!f.a_demander.isEmpty && !f.a_verifier_sur_place.isEmpty, "\(f.id) : preuves et gestes")
}
let puretech = knowledge.faults(read("Peugeot 208 1.2 PureTech 82 ch", "2018"))
check(puretech.first?.named == true && puretech.first?.fault.nom.lowercased().contains("puretech") == true, "PureTech nommé")
check(!knowledge.faults(read("Peugeot 208 1.6 BlueHDi", "2018", "Diesel")).contains { $0.fault.nom.lowercased().contains("puretech") }, "un diesel n'a pas la panne PureTech")

func ids(_ lines: String...) -> [String] { knowledge.faults(Reader.read(lines, today: today)).map(\.id) }
check(!ids("Peugeot 208 1.6 VTi 120", "2014", "Essence").contains("puretech-12"), "un 1.6 n'a pas la panne du 1.2")
same(ids("Peugeot 3008 2017", "Essence", "Boîte automatique").sorted(), ["puretech-12", "thp-16"], "3008 essence automatique 2017 : deux moteurs possibles")
same(ids("Peugeot 3008 1.6 THP 165", "2017", "Essence", "Automatique"), ["thp-16"], "moteur nommé : un seul")
check(ids("Nissan Qashqai 2015", "Essence").contains("tce-12-digt"), "Qashqai 2015 essence : 1.2 DIG-T possible")
check(!ids("Nissan Qashqai 2018", "Essence", "Automatique").contains("tce-12-digt"), "Qashqai 2018 : hors de la période visée")
check(!ids("Volkswagen Golf 2018", "1.4 TSI").contains("tsi-ea111"), "Golf 2018 : autre génération de moteur")

// MARK: Entreprises
check(CompanySearch.validNumber("732 829 320"), "SIREN valide")
check(CompanySearch.validNumber("73282932000074"), "SIRET valide")
check(!CompanySearch.validNumber("732829321"), "SIREN faux")
check(!CompanySearch.validNumber("12345"), "trop court")
let json = #"{"results":[{"siren":"732829320","nom_complet":"AUTO EXEMPLE","etat_administratif":"C","activite_principale":"45.11Z","date_creation":"2015-01-01","siege":{"adresse":"1 RUE DU TEST"}}],"total_results":1}"#
let answer = try CompanySearch.parse(Data(json.utf8))
same(answer.companies.first?.open, false, "entreprise fermée")
check(answer.companies.first?.isCarTrade == true, "45.11Z : commerce de voitures")
func trade(_ code: String) -> Bool { Company(siren: "", name: "", open: true, activities: [code], since: nil, address: "").isCarTrade }
check(trade("47.81Y") && trade("95.31G") && trade("46.71G") && trade("47.92G"), "codes de 2027")
check(!trade("47.81Z") && !trade("56.10A"), "un marché ou un restaurant ne vend pas de voitures")
check(!CompanySearch.sentence(CompanyAnswer(total: 0, companies: []), byNumber: true).contains("n'existe pas"), "non trouvé ne veut pas dire inexistant")
check(CompanySearch.sentence(answer, byNumber: true).contains("fermée"), "phrase pour une entreprise fermée")
same(CompanySearch.url("garage & cie")?.absoluteString.contains("%26"), true, "adresse échappée")

// MARK: Enregistrement
let saved = try JSONDecoder().decode([Listing].self, from: JSONEncoder().encode([proved] + samples))
same(saved.first, proved, "une annonce se relit à l'identique")

// MARK: Avant de payer
let rib = PaymentReader.read(["RELEVÉ D'IDENTITÉ BANCAIRE", "Titulaire du compte : M. JEAN MARTIN", "IBAN FR76 3000 6000 0112 3456 7890 189", "BIC AGRIFRPP"])
same(rib.accounts, [Account(start: "FR76", end: "0189")], "un RIB français")
same(rib.holder, "M. JEAN MARTIN", "le titulaire")
check(!rib.broken && rib.asks.isEmpty, "un RIB normal ne déclenche rien")
same(PaymentReader.read(["IBAN : FR76 3OOO 6OOO O112 3456 789O 189"]).accounts.count, 1, "des O lus pour des 0")
same(PaymentReader.read(["FR76 3000 6000 0112", "3456 7890 189"]).accounts.count, 1, "un IBAN sur deux lignes")
same(PaymentReader.read(["voici mon iban DE89370400440532013000 merci"]).accounts.first?.country, "DE", "un IBAN allemand au milieu d'un message")
same(PaymentReader.read(["LT12 1000 0111 0100 1000"]).accounts.first?.country, "LT", "un IBAN lituanien")
check(PaymentReader.read(["IBAN FR76 3000 6000 0112 3456 7890 188"]).broken, "une clé fausse se voit")
check(PaymentReader.read(["Fiat 500X de 2015, 98 000 km, 130 ch", "Le prix est de 12 500 €", "au 06 12 34 56 78"]).isEmpty, "une annonce n'est pas un RIB")
same(PaymentReader.read(["Titulaire", "SARL DUPONT AUTO", "IBAN"]).holder, "SARL DUPONT AUTO", "le titulaire sur la ligne suivante")
same(PaymentReader.sameName("M. JEAN MARTIN", "Martin Automobiles"), true, "un nom en commun")
same(PaymentReader.sameName("KOFFI PAUL", "AUTO EXEMPLE 75"), false, "deux noms différents")
same(PaymentReader.sameName("KOFFI PAUL", "Garage Auto"), nil, "un nom de vendeur trop vague ne se compare pas")
for (line, ask) in [("Vous pouvez payer par PCS ou Transcash", MoneyAsk.coupon), ("envoyez par Western Union", .cash), ("je prends le bitcoin", .crypto), ("PayPal entre proches svp", .friends),
                    ("Voici le RIB de ma femme", .newAccount), ("mon compte est bloqué, prenez cet autre RIB", .newAccount), ("il faut payer les frais de livraison", .fees), ("cliquez sur ce lien pour recevoir", .link), ("il me faut un acompte pour la garder", .deposit), ("Envoyez 300 € pour la bloquer", .deposit)] {
    check(PaymentReader.read([line]).asks.contains { $0.ask == ask }, "message « \(line) »")
}
check(PaymentReader.read(["Bonjour, la voiture est disponible demain à 14 h", "Je vous attends avec la carte grise et les deux clés"]).isEmpty, "un message normal ne déclenche rien")
let talk = PaymentReader.read(["Oui mais il me faut un acompte pour", "la garder. Mon compte est bloqué,", "prenez cet autre RIB", "Il faut aussi régler les frais de", "livraison"])
same(talk.asks.map(\.ask), [.newAccount, .deposit, .fees], "des phrases coupées par la mise en page")
same(talk.asks.last?.quote, "Il faut aussi régler les frais de livraison", "la phrase entière est citée")
let mine = Proofs.message(read("Renault Captur 2018", "Acompte 600 €", "5 200 €"), []).components(separatedBy: "\n")
check(PaymentReader.read(mine).asks.isEmpty, "le message de l'acheteur n'est pas pris pour une demande")
check(PaymentReader.read(["Je ne verse pas", "d'acompte avant d'avoir vu la voiture"]).asks.isEmpty, "même coupé en deux")
var pressed = read("Renault Captur 2018", "5 200 €")
pressed.payment = talk
check(report(pressed).finding("paie-deposit")?.level == .alert && report(pressed).verdict == .stop, "acompte et autre compte par message : ne rien payer")
var paying = read("AUTO EXEMPLE 75 · Il y a 2 j", "Renault Captur 2018", "5 200 €", "82 000 km")
paying.payment = rib
check(report(paying).finding("paie-nom") != nil && report(paying).finding("paie-ok") == nil, "le compte n'est pas au nom du vendeur")
paying.payment?.holder = nil
check(report(paying).finding("paie-ok") != nil, "un IBAN bien formé renvoie à la vérification de la banque")
paying.payment?.add(PaymentReader.read(["IBAN DE89 3704 0044 0532 0130 00"]))
check(report(paying).finding("paie-change")?.level == .alert && report(paying).finding("paie-pays") != nil, "le compte a changé, et il est à l'étranger")
check(!String(data: try JSONEncoder().encode(paying), encoding: .utf8)!.contains("30006000"), "l'IBAN entier n'est jamais gardé")

// MARK: L'annonce suivie dans le temps
let later = Calendar(identifier: .gregorian).date(byAdding: .day, value: 40, to: today)!
var watched = read("Peugeot 208 1.2 PureTech 82 ch", "9 490 €", "Mise en circulation 03/2018", "71 300 km", "Essence", "Acompte 300 €")
watched.added = today
watched.fixedPrice = 9_400
watched.proofs["ct"] = ProofRecord(state: .received)
let cheaper = try Follow.refresh(watched, with: read("Peugeot 208", "8 900 €", "71 300 km"), today: later)
same(cheaper.price, 8_900, "le nouveau prix remplace la correction")
same(cheaper.year, 2018, "l'année non recapturée est gardée")
check(cheaper.id == watched.id && cheaper.proofs["ct"] != nil && !cheaper.deposits.isEmpty, "le travail déjà fait est gardé")
same(cheaper.history.map(\.price), [9_490, 8_900], "les deux prix sont notés")
let followed = report(cheaper)
check(followed.finding("suivi-prix")?.title.contains("baissé") == true && followed.finding("suivi-duree") != nil && followed.finding("suivi-km") == nil, "prix en baisse, en ligne depuis plus d'un mois")
let rolled = try Follow.refresh(cheaper, with: read("Peugeot 208", "8 900 €", "58 000 km"), today: later)
check(report(rolled).finding("suivi-km")?.level == .alert, "le kilométrage de l'annonce a baissé")
do { _ = try Follow.refresh(watched, with: read("Renault Clio 2018", "7 000 €")); check(false, "une autre voiture est refusée") } catch { check(true, "") }
check(samples.allSatisfy { report($0, samples).findings.allSatisfy { !$0.id.hasPrefix("suivi") && $0.id != "jumelle" } }, "une annonce jamais reprise n'a pas de suivi")
let copy = read("Peugeot 208 2018", "8 200 €", "71 300 km")
check(report(copy, [watched]).finding("jumelle") != nil && report(copy, [samples[0]]).finding("jumelle") == nil, "la même voiture sous deux annonces")

// MARK: Importée, ancienne plaque
let abroad = read("Volkswagen Golf 2017", "Véhicule importé d'Allemagne", "12 500 €", "98 000 km")
check(report(abroad).finding("import") != nil && report(abroad).proofs.contains { $0.id == "import" }, "une voiture importée")
for line in ["Peu importe l'heure", "Point important : pneus neufs", "Jantes d'origine"] { check(!read("Renault Clio", line).hasClue(.imported), "« \(line) » n'est pas une importation") }
same(Reader.plate(Reader.fold("Immatriculation : 1234 AB 75")), "1234 AB 75", "l'ancien format de plaque")
same(Reader.plate(Reader.fold("Plaque 456 CDE 2A")), "456 CDE 2A", "l'ancien format, en Corse")
same(Reader.plate(Reader.fold("Moteur 130 ch 75")), nil, "une puissance n'est pas une plaque")
same(Reader.plate(Reader.fold("Immatriculation AB-123-CD")), "AB-123-CD", "le format actuel")

// MARK: Ne rien perdre
let old = "[{\"id\":\"\(UUID().uuidString)\",\"text\":\"vieille version\",\"make\":\"Renault\"},{\"n'importe\":1}]".data(using: .utf8)!
let reread = Archive.ads(from: old)
check(reread?.ads.first?.make == "Renault" && reread?.ads.count == 1 && reread?.lost == 1, "une ancienne version se relit, une ligne abîmée n'emporte pas le reste")
check(Archive.ads(from: Data("abc".utf8)) == nil, "un fichier illisible est reconnu")
let photo = "\(UUID().uuidString).img"
var kept = cheaper
kept.images = [photo, "../../annonces.json"]
kept.payment = rib
let packed = try Archive.pack([kept] + samples, images: [photo: Data([1, 2, 3]), "../../annonces.json": Data([9])], now: today)
let back = try Archive.unpack(packed)
check(back.ads.count == 1 && back.lost == 0 && back.images[photo] == Data([1, 2, 3]), "la sauvegarde se relit, sans les exemples")
check(back.images.count == 1 && back.ads[0].images == [photo], "un nom de fichier piégé est refusé")
var expected = kept
expected.images = [photo]
same(back.ads.first, expected, "l'annonce sauvegardée revient à l'identique")
check((try? Archive.unpack(Data("{\"app\":\"Autre\"}".utf8))) == nil, "un autre fichier est refusé")

// MARK: Le dossier
paying.plate = "AB-123-CD"
paying.payment?.holder = "KOFFI PAUL"
let pages = Dossier.blocks(report(paying), full: true, today: today).map(\.text).joined(separator: "\n")
check(!["EXEMPLE 75", "KOFFI", "AB-123-CD", "FR76", "DE89"].contains(where: pages.contains), "ni vendeur, ni plaque, ni compte dans le dossier")
check(pages.contains(Dossier.blind) && pages.contains("ni une expertise"), "le dossier dit ses limites")
check(!Dossier.blocks(captur, full: false, today: today).contains { $0.text == "Fiabilité du modèle" }, "sans analyse ouverte, pas de fiabilité dans le dossier")

// MARK: Le ton : jamais d'accusation, jamais de texte provisoire
let everyAsk = { () -> Listing in var ad = paying; ad.payment?.asks = MoneyAsk.allCases.map { MoneyHit(ask: $0, quote: "phrase") }; ad.payment?.broken = true; return ad }()
for r in samples.map({ report($0, samples) }) + [checked, followed, report(rolled), report(copy, [watched]), report(abroad), report(everyAsk)] {
    for f in r.findings {
        let all = Reader.fold([f.title, f.detail, f.action ?? ""].joined(separator: " "))
        check(!Reader.has("arnaqueu|escroc|voleu|malhonnete|trafique|n'existe pas|todo", all), "mot interdit dans « \(f.title) »")
        check(f.level > .caution || f.action != nil, "« \(f.title) » dit quoi faire")
    }
}

// Un acompte et un paiement en plusieurs fois chez un professionnel : rien à verser avant le contrat de crédit
check(captur.finding("plusieurs-fois")?.detail.contains("L312-46") == true, "acompte avant le crédit : la règle est dite")
let noDeposit = Reader.read(["Renault Captur 2018", "AUTO EXEMPLE 75", "Garantie 12 mois", "Paiement en plusieurs fois", "5 200 €"], today: today)
check(report(noDeposit).finding("plusieurs-fois").map { !$0.detail.contains("L312-46") } ?? false, "sans acompte, la règle n'est pas citée")

// MARK: Le décor : aucune valeur impossible, à toutes les tailles et à tous les instants
struct Checker: Brush {
    final class Count { var shapes = 0, wrong = 0 }
    let count: Count
    private func see(_ v: Double...) { count.shapes += 1; if v.contains(where: { !$0.isFinite || abs($0) > 100_000 }) { count.wrong += 1 } }
    private func see(_ o: Outline) {
        for s in o.steps {
            switch s {
            case .move(let p), .line(let p): see(p.x, p.y)
            case .quad(let a, let p): see(a.x, a.y, p.x, p.y)
            case .curve(let a, let b, let p): see(a.x, a.y, b.x, b.y, p.x, p.y)
            case .close: break
            case .box(let x, let y, let w, let h, let r): see(x, y, w, h, r); if w < 0 || h < 0 || r < 0 { count.wrong += 1 }
            case .oval(let x, let y, let w, let h): see(x, y, w, h); if w < 0 || h < 0 { count.wrong += 1 }
            }
        }
    }
    mutating func fill(_ o: Outline, _ ink: Ink) { see(o) }
    mutating func stroke(_ o: Outline, _ ink: Ink, _ width: Double, dash: [Double], phase: Double) { see(o); see(width, phase); if dash.contains(where: { $0 <= 0 }) { count.wrong += 1 } }
    mutating func text(_ s: String, _ at: Spot, _ size: Double, _ ink: Ink, width: Double?, lead: Bool) { see(at.x, at.y, size); if size <= 0 { count.wrong += 1 } }
    mutating func group(x: Double, y: Double, sx: Double, sy: Double, turn: Double, alpha: Double, _ body: (inout Checker) -> Void) { see(x, y, sx, sy, turn, alpha); body(&self) }
}
let seen = Checker.Count()
for (w, h, ground) in [(440.0, 956.0, 520.0), (375, 667, 230), (466, 678, 372), (951, 669, 548), (669, 951, 560), (678, 466, 380), (320, 480, 180)] {
    for camera in stride(from: -0.12, through: 3.12, by: 0.27) {
        for t in [-1.0, 0, 0.4, 1.8, 2.36, 2.8, 9] {
            var r = Road(width: w, height: h, focus: 0...(w > h ? w / 2 : w), ground: ground, top: 30, camera: camera, clock: max(0, t), since: [t, t, t, t])
            r.leave = t == 9 ? 0.7 : 0
            var b = Checker(count: seen)
            r.draw(&b)
        }
    }
}
check(seen.wrong == 0 && seen.shapes > 100_000, "décor : \(seen.wrong) valeurs impossibles sur \(seen.shapes)")

// MARK: Les autres pays
for (land, tongue, app) in [(Land.gb, Lang.en, Lang.fr), (.de, .de, .fr), (.be, .fr, .fr), (.be, .nl, .nl)] {
    Land.home = land
    Lang.app = app
    let ads = Samples.listings(land, today: today), where_ = "\(land) \(tongue)"
    let reports = ads.map { report($0, ads) }
    check(ads.allSatisfy { $0.land == land && $0.tongue == tongue }, "\(where_) : pays et langue de l'annonce")
    same(ads.map(\.carName), ["Renault Captur", "Peugeot 208", "Toyota Yaris"], "\(where_) : modèles")
    same(ads.map(\.year), [2018, 2018, 2016], "\(where_) : années")
    same(ads.map(\.prices.count), [1, 1, 1], "\(where_) : un prix par annonce")
    same(ads[0].kms.count, 2, "\(where_) : deux kilométrages")
    same(Set(ads[0].fuels.map(\.value)), [.essence, .diesel], "\(where_) : deux carburants")
    same(ads[0].warranties.map(\.value), [12, 6], "\(where_) : deux garanties")
    same(ads[0].deposits.count, 1, "\(where_) : acompte")
    same(ads.map { $0.gearboxes.first?.value }, [.automatique, .manuelle, .automatique], "\(where_) : boîtes")
    same(ads.map(\.sellerKind), [.pro, .particulier, .particulier], "\(where_) : vendeurs")
    same(reports[0].verdict, .stop, "\(where_) : le Captur est arrêté")
    check(reports[2].verdict == .fine, "\(where_) : la Yaris est claire")
    for id in ["carburant", "acompte", "garantie-double", "messages", "siret"] { check(reports[0].finding(id) != nil, "\(where_) : constat \(id)") }
    check(reports[1].finding("panne-puretech-12") != nil, "\(where_) : panne connue")
    same(Compare.rank(reports).best, ads[2].id, "\(where_) : la Yaris l'emporte")
    let p = Samples.payment(land)
    same(p.accounts.count, 2, "\(where_) : deux comptes")
    check(!p.broken && p.asks.contains { $0.ask == .newAccount }, "\(where_) : changement de compte")
    let ct = DocumentReader.read(Samples.inspection(land), land: land, today: today)
    same(ct.kind, .inspection, "\(where_) : contrôle reconnu")
    check((ct.readings.last?.km ?? 0) > 80_000 && ct.plate != nil, "\(where_) : compteur et plaque du contrôle")
    same(Samples.watched(ads[1], today: today).prices.first?.value, land == .gb ? 6790 : 8790, "\(where_) : baisse de prix suivie")
}
Land.home = .fr
Lang.app = .fr
same(read("Renault Clio", "£4,500", "61,000 miles").land, .gb, "des livres et des miles : Royaume-Uni")
same(read("Renault Clio", "4 500 €", "61 000 km").land, .fr, "sans indice, le pays choisi")
do {
    let a = read("Peugeot 208 1.2 PureTech 82", "9.490 €", "Kilometerstand | Erstzulassung", "71.300 km | 03/2018", "Getriebe | Kraftstoffart", "Schaltgetriebe | Benzin", "Leistung | Fahrzeughalter", "60 kW (82 PS) | 1", "HU | Türen", "11/2027 | 5")
    same([a.year, a.km, a.price], [2018, 71_300, 9_490], "page allemande en colonnes")
    let b = read("2018 (68) Ford Fiesta 1.0T EcoBoost ST-Line 5dr", "£8,995", "£165 pm", "52,310 miles", "Manual", "Petrol", "Cat S", "Dealer", "You may also like", "£6,500", "2016 Ford Focus")
    same([b.year, b.km, b.price], [2018, 52_310, 8_995], "page britannique")
    same(b.sellerKind, .pro, "« Dealer » seul sur sa ligne")
    same(b.trim, "1.0t ecoboost", "version 1.0T")
    check(b.hasClue(.damaged), "« Cat S » : voiture accidentée")
    let c = read("VW Golf VII 1.6 TDI Comfortline", "12.900 € VB", "145.000 km", "EZ 06/2016", "Diesel", "Schaltgetriebe", "Unfallfrei", "Finanzierung ab 149 € mtl.", "Händler")
    same([c.year, c.km, c.price], [2016, 145_000, 12_900], "liste allemande")
    same(c.trim, "1.6 tdi", "version TDI")
    check(!c.hasClue(.damaged), "« Unfallfrei » n'est pas un accident")
}
same(read("VW Golf Automatik", "9.500 €", "EZ 03/2018", "Klimaautomatik, Sitzheizung, scheckheftgepflegt").land, .de, "des mots allemands : Allemagne")
check(Register.belgian("0403.170.701") && !Register.belgian("0403.170.702"), "clé d'un numéro d'entreprise belge")
check(Register.german("DE136695976") && !Register.german("DE136695977"), "clé d'un numéro de TVA allemand")
same(Register.companiesHouse("2050399"), "02050399", "numéro britannique complété")
same(Register.companiesHouse("sc 036386"), "SC036386", "numéro écossais")
same(Register.companiesHouse("Arnold Clark"), nil, "un nom n'est pas un numéro")

let mot = DocumentReader.read(["MOT test certificate", "Registration number | Country of registration", "AA12 BBB | GB", "Mileage", "47,535 miles", "Mileage history", "38,629 miles 18.03.2017",
                               "Repair immediately (major defects):", "None", "Date of the test | Expiry date", "22.03.2018 | 21.03.2019"], land: .gb, today: today)
same(mot.plate, "AA12 BBB", "MOT : plaque sous son intitulé")
same(mot.latest, Day(2018, 3, 22), "MOT : jour du contrôle, pas l'échéance")
same(mot.readings.first, Reading(day: Day(2018, 3, 22), km: 47_535), "MOT : compteur du jour")
check(!mot.major && !mot.critical, "MOT : « None » sous l'intitulé")
let past = DocumentReader.read(["Check MOT history", "AB18 CDE", "MOT valid until", "14 November 2027", "Date tested", "13 November 2026", "PASS", "Mileage", "44,120 miles", "Expiry date", "14 November 2027",
                                "Date tested", "13 November 2026", "FAIL", "Mileage", "44,118 miles", "Repair immediately (major defects):", "Brake disc worn", "Date tested", "10 November 2025", "PASS", "Mileage", "49,300 miles"], land: .gb, today: today)
same(past.kind, .histovec, "historique MOT reconnu")
same(past.readings.map(\.km), [44_120, 44_118, 49_300], "historique MOT : compteurs")
same(past.readings.last?.day, Day(2025, 11, 10), "historique MOT : chaque compteur a sa date")
check(!past.major, "historique MOT : raté puis réussi le même jour")
do {
    var ad = Samples.listings(.gb, today: today)[1]
    ad.proofs["histovec"] = ProofRecord(state: .received, facts: past)
    check(report(ad).findings.contains { $0.level == .alert }, "un compteur qui recule d'un MOT à l'autre est une alerte")
}

let pass = DocumentReader.read(["CAR-PASS", "Numéro du document: 1122-1113-4776 | Valable jusqu'au: 20/12/2026", "Numéro de châssis: VF3CCHNZTJW123456", "Marque/Modèle: PEUGEOT 208", "Contrôle après accident nécessaire: Non",
                                "Première mise en circulation: 14/05/2018", "Km / Date", "71 250 | 20/10/2026", "58 400 | 03/09/2025", "31 020 | 11/06/2022"], land: .be, today: today)
same(pass.kind, .histovec, "Car-Pass reconnu")
same(pass.readings.map(\.km), [71_250, 58_400, 31_020], "Car-Pass : kilométrages sans unité")
same(pass.readings.last?.day, Day(2022, 6, 11), "Car-Pass : dates")
same(pass.until, Day(2026, 12, 20), "Car-Pass : validité")
same(pass.accidentCheck, false, "Car-Pass : pas de contrôle après accident")
let pas = DocumentReader.read(["Car-Pass", "Geldig tot:", "28/02/2027", "Chassisnummer: VF3CCHNZTJW123456", "Keuring na ongeval noodzakelijk: Ja", "Km / Datum", "60.621 15/12/2026", "64.100 02/02/2024"], land: .be, today: today)
same([pas.readings.first?.km, pas.readings.last?.km], [60_621, 64_100], "Car-Pass néerlandais : kilométrages")
same(pas.until, Day(2027, 2, 28), "Car-Pass néerlandais : validité")
same(pas.accidentCheck, true, "Car-Pass néerlandais : contrôle après accident")
do {
    var ad = Samples.listings(.be, today: today)[1]
    ad.proofs["histovec"] = ProofRecord(state: .received, facts: pass)
    check(report(ad).findings.contains { $0.id == "doc-carpass" }, "un Car-Pass périmé se signale")
    ad.proofs["histovec"] = ProofRecord(state: .received, facts: pas)
    let ids = Set(report(ad).findings.map(\.id))
    check(ids.isSuperset(of: ["doc-accident", "doc-baisse"]) && !ids.contains("doc-carpass"), "Car-Pass : contrôle après accident et compteur qui baisse")
}
check(Register.of(.be)?.url("BE 0403.170.701")?.absoluteString.contains("toonondernemingps.html?ondernemingsnummer=0403170701") == true, "fiche BCE ouverte par le numéro")
check(Register.of(.be)?.url("Garage Exemple")?.absoluteString.contains("searchWord=Garage%20Exemple") == true, "recherche BCE par le nom")
check(Register.of(.be)?.wrong("0403.170.702") != nil && Register.of(.be)?.wrong("Auto 2000") == nil, "numéro belge faux signalé")

same(Scan.oneUnit(["82 000 km", "79 000 km"]), ["82 000", "79 000 km"], "unité écrite une fois")
same(Scan.oneUnit(["12 mois", "6 mois"]), ["12", "6 mois"], "durée écrite une fois")
same(Scan.oneUnit(["£4,300", "£4,500"]), ["£4,300", "£4,500"], "livres inchangées")
same(Scan.oneUnit(["Essence", "Hybride rechargeable"]), ["Essence", "Hybride rechargeable"], "carburants inchangés")

// MARK: Les règles allemandes
let hu = DocumentReader.read(["Bericht über die Hauptuntersuchung", "Amtliches Kennzeichen: B-XY 123", "Datum der HU: 14.02.2026", "Stand des Wegstreckenzählers: 131.450 km", "Der Kilometerstand ist nicht plausibel", "Ergebnis: erhebliche Mängel",
                              "Nächste HU: 28.02.2028"], land: .de, today: today)
same(hu.kind, .inspection, "rapport HU reconnu")
same(hu.latest, Day(2026, 2, 14), "HU : jour du contrôle")
same(hu.readings, [Reading(day: Day(2026, 2, 14), km: 131_450)], "HU : compteur")
check(hu.major && hu.counterDoubt == true, "HU : défauts et compteur douteux")
do {
    var ad = Samples.listings(.de, today: today)[1]
    ad.proofs["ct"] = ProofRecord(state: .received, facts: hu)
    let ids = Set(report(ad).findings.map(\.id))
    check(ids.isSuperset(of: ["doc-compteur", "doc-majeure"]), "HU : le compteur douteux est une alerte")
    check(!report(ad).proofs.contains { $0.id == "histovec" }, "Allemagne : aucun rapport HistoVec demandé")
    check(!Proofs.message(ad, report(ad).faults, today: today).localizedCaseInsensitiveContains("siret"), "Allemagne : aucun SIRET demandé")
}
func clues(_ lines: String...) -> Set<Clue> { Set(Reader.read(["VW Golf", "9.500 €", "EZ 03/2018", "120.000 km", "Schaltgetriebe", "Benzin"] + lines, today: today).clues.map(\.clue)) }
check(clues("Ohne Anzahlung keine Termine").contains(.deposit), "acompte exigé sans montant")
check(clues("Nur mit Anzahlung zu reservieren").contains(.deposit), "réservation contre acompte")
check(!clues("Finanzierung mit und ohne Anzahlung möglich").contains(.deposit), "un apport de crédit n'est pas un acompte demandé")
check(!clues("Kein Notverkauf").contains(.urgency), "« Kein Notverkauf »")
check(!clues("Ein Scheckheft ist nicht vorhanden").contains(.invoices), "carnet absent")
check(clues("Kein gültiger TÜV vorhanden").contains(.noInspection), "pas de TÜV")
check(!clues("Deutsches Fahrzeug, kein Import").contains(.imported), "« kein Import »")
check(clues("Unfallschaden, der fachgerecht repariert wurde").contains(.damaged), "accident réparé annoncé")
check(clues("im Kundenauftrag verkauft").contains(.onBehalf), "vente pour un client")
check(Register.of(.de)?.wrong("DE 136695977") != nil && Register.of(.de)?.wrong("DE 136695976") == nil && Register.of(.de)?.wrong("Autohaus Beispiel 2000") == nil, "numéro de TVA allemand faux signalé")
for land in Land.allCases where land != .fr {
    let other = Law.of(land), home = Law.of(.fr)
    check(other.inspection != home.inspection && other.papers != home.papers && other.deposit != home.deposit && other.warrantyLink != home.warrantyLink, "\(land) a ses propres règles")
    check(!LegalPage.help.blocks(land).contains { b in b.link.map { $0.contains("gouv.fr") } ?? false }, "\(land) a ses propres secours")
}
check(Set(read("Peugeot 208", "9 490 €", "Sans acompte, pas de visite").clues.map(\.clue)).contains(.deposit), "acompte exigé, en français")
check(Set(read("Renault Clio", "£4,300", "2018", "51,000 miles", "Deposit required to hold the car").clues.map(\.clue)).contains(.deposit), "acompte exigé, en anglais")

// MARK: L'animation d'analyse
let marks = Scan.marks(captur.listing)
check(marks.count <= 6 && marks.count >= 4, "l'analyse montre de 4 à 6 informations")
check(marks.contains { $0.id == "km" && $0.doubt && $0.quotes.count == 2 }, "les deux kilométrages s'allument ensemble")
check(Scan.marks(samples[1]).allSatisfy { !$0.quotes.isEmpty }, "chaque information montrée est citée dans l'annonce")
let three = Samples.ads(.fr).map { Reader.read($0, today: today) }
same(Scan.groups(three), [[0], [1], [2]], "trois voitures, trois annonces")
same(Scan.groups([three[1], read("Options : climatisation, GPS", "Je vends ma voiture, première main."), three[2]]), [[0, 1], [2]], "la suite d'une annonce la rejoint")
same(Scan.groups([read("Peugeot 208", "9 490 €"), read("71 300 km", "Essence", "Manuelle")]), [[0, 1]], "prix puis détails : la même voiture")
same(Scan.groups([three[1], three[1]]), [[0, 1]], "deux fois la même page")
same(Scan.groups([]), [], "aucune image")

// MARK: Les traductions
Texts.load = { try? Data(contentsOf: URL(fileURLWithPath: folder + "/textes.\($0.rawValue).json")) }
for lang in [Lang.en, .de, .nl] where FileManager.default.fileExists(atPath: folder + "/textes.\(lang.rawValue).json") {
    Lang.app = lang
    for land in Land.allCases {
        Land.home = land
        for ad in Samples.listings(land, today: today) {
            let r = report(ad), text = Dossier.blocks(r, full: true, today: today).map(\.text).joined(separator: "\n") + Proofs.message(ad, r.faults, today: today)
            check(text.range(of: #"\{\d\}"#, options: .regularExpression) == nil, "\(lang) \(land) : emplacement oublié")
        }
        for page in LegalPage.allCases { check(page.blocks(land).allSatisfy { ($0.text ?? "").range(of: #"\{\d\}"#, options: .regularExpression) == nil }, "\(lang) \(land) : emplacement oublié dans \(page)") }
    }
}
Land.home = .fr
Lang.app = .fr

// MARK: Vitesse
let start = Date()
for _ in 0..<50 { _ = report(Reader.read(Samples.ads(.fr)[0], today: today), samples) }
let each = Date().timeIntervalSince(start) / 50
check(each < 0.25, "une analyse en \(Int(each * 1000)) ms")

print(failures == 0 ? "OK : \(count) essais, \(Int(each * 1000)) ms par analyse" : "ÉCHEC : \(failures) essais sur \(count)")
exit(failures == 0 ? 0 : 1)
