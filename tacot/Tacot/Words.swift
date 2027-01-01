import Foundation

// Les mots des annonces, langue par langue. Tout est écrit sous sa forme simplifiée (Reader.fold) : minuscules, sans accents ni
// trémas. « Händler » s'écrit donc « handler », et « groß » « gross ».

struct Words {
    let lang: Lang
    /// Des mots courants, pour reconnaître la langue d'une annonce.
    let marks: String
    /// Ce qui annonce, sous une annonce, la liste des autres.
    let others: String
    let deposit: String
    /// Une ligne qui parle d'argent, mais pas du prix de la voiture.
    let notPrice: String
    let priceLabel: String
    let distanceLabel: String
    /// Devant une distance : elle date un entretien, ce n'est pas le compteur.
    let past: String
    let yearLabel: String
    let warranty: String
    let fuels: [(Fuel, String)]
    let automatic: String
    let manual: String
    /// « Climatisation automatique », « phares automatiques » : rien à voir avec la boîte.
    let notBox: String
    let clues: [(Clue, String)]
    let sellerLabel: String
    let privately: String
    let trade: String
    let tradeName: String

    static func of(_ lang: Lang) -> Words {
        switch lang {
        case .fr: return french
        case .en: return english
        case .de: return german
        case .nl: return dutch
        }
    }

    /// Les noms de moteurs et de boîtes sont les mêmes partout.
    static let dieselNames = "(?:blue)?hdi|dci|tdi|cdti|cdi|tdci|jtdm?|multijet|crdi|d-4d|bluehdi"
    static let petrolNames = "puretech|vti|thp|tce|tsi|tfsi|ecoboost|dig-t|multiair|t-gdi|gdi"
    static let hybridNames = "phev|hev\\b|e-?tense|tce e-tech"
    static let boxNames = "bva\\d?|eat ?[68]|e-?at8|dsg\\d?|s[- ]?tronic|edc\\b|x-?tronic|cvt\\b|powershift|tiptronic|ddct|dct\\d?"

    // MARK: Français (France, Belgique)

    static let french = Words(
        lang: .fr,
        marks: "je|vends|vendeur|avec|voiture|annee|kilometrage|essence|boite|prix|acompte|controle technique|mise en circulation|proprietaire|manuelle|automatique|dans|une|est|tres|etat|il y a|particulier|professionnel",
        others: "annonces (?:similaires|du vendeur|susceptibles)|vous aimerez aussi|pourraient? vous (?:interesser|plaire)|autres annonces (?:du|de ce) vendeur",
        deposit: "acompte|arrhes|reservation|reserver|caution",
        notPrice: "/ ?mois|par mois|mensualite|frais|cote|neuf|au lieu",
        priceLabel: "prix",
        distanceLabel: "kilometrage",
        past: "(?<![a-z])(?:a|vers|tous les|des|il y a)",
        yearLabel: "(?:annee(?: de construction)?|mise en circulation|1ere immat[a-z]*|premiere immatriculation|mec|millesime)",
        warranty: "garantie[^\\d\\n]{0,14}(\\d{1,2}) ?(mois|ans?\\b)|(\\d{1,2}) ?(mois|ans?) (?:de )?garantie",
        fuels: [(.hybride, "hybride|hybrid\\b|rechargeable|" + hybridNames),
                (.diesel, "(?<![a-z])(?:diesel|gazole|gasoil|mazout|" + dieselNames + ")(?![a-z])"),
                (.essence, "(?<![a-z])(?:essence|sans plomb|sp ?9[58]|" + petrolNames + ")(?![a-z])"),
                (.electrique, "100 ?% ?elec|(?:voiture|vehicule|motorisation|moteur|energie|carburant) ?:? ?electrique|^electrique$"),
                (.gpl, "(?<![a-z])(?:gpl|lpg|bicarburation)(?![a-z])")],
        automatic: "(?<![a-z])(?:boite auto|b\\.?v\\.?a\\b|automatique|" + boxNames + ")",
        manual: "(?<![a-z])(?:boite man|manuelle|b\\.?v\\.?m\\b|bvm\\d?|boite mecanique)",
        notBox: "clim|feux|phare|essuie|frein|parking|allumage|coffre|hayon|portes?\\b",
        clues: [
            (.deposit, "acompte (?:obligatoire|demande|exige|a verser|pour (?:reserver|bloquer|la (?:garder|bloquer)))|sans acompte,? (?:pas de|aucune?)|(?:reserv|bloqu)\\w* (?:avec|contre|apres|sous) (?:un )?acompte|(?:verser|versez|contre) (?:un |une )?(?:acompte|arrhes)"),
            (.installments, "(?:plusieurs|\\d) ?(?:fois|versements|tranches)|en tranches|facilites? de paiement|\\d ?(?:a|-) ?\\d ?fois|paiement echelonne"),
            (.onlyMessages, "message prive|en mp\\b|\\bpar mp\\b|\\binbox\\b|en dm\\b|telegram|uniquement (?:par |sur )?(?:whatsapp|message|sms)"),
            (.urgency, "a saisir|urgent|ne (?:laissez|ratez|manquez) pas|premier arrive|vite vite|depechez|derniere chance|partira vite"),
            (.noInspection, "sans (?:ct\\b|controle technique)|(?:ct|controle technique) (?:a faire|a prevoir|non fourni|a refaire|expire)|pas de (?:ct\\b|controle technique)|(?:non|pas) controlee?(?: pour la vente)?|refusee? au controle"),
            (.inspection, "controle technique|controlee? (?:pour la vente|ok)|controle pour (?:la )?vente|(?<![a-z])ct (?:ok|vierge|valide|neuf|recent|du|de|-|moins|\\d)"),
            (.asIs, "vendue? en l'?etat|dans l'etat|pour pieces|non roulant|moteur (?:hs|casse|a refaire)|boite (?:hs|a refaire)|sans garantie"),
            (.paperwork, "sans (?:carte grise|car-?pass|papiers)|pas de car-?pass|carte grise (?:etrangere|en cours|perdue|bloquee)|certificat de vente seul|plaques? (?:ww|w garage)|procedure ve[ir]|veh?icule gage"),
            (.export, "vendue? (?:a l'|pour l')?export|marchand (?:ou|et) export|export uniquement|(?<![a-z])(?:pour|prix) (?:l')?(?:export|marchand)"),
            (.imported, "(?<![a-z])(?<!peu |qu'|n')import(?:ee?s?|ation)?(?![a-z])|quitus|certificat de conformite|(?:provenance|origine|vient) (?:d'|de |du |des )?(?:allemagne|allemande|belgique|belge|espagne|italie|luxembourg|pays[- ]bas|hollande|suisse|pologne)"),
            (.invoices, "factures?|carnet (?:d'entretien|a jour|complet)|entretien (?:a jour|suivi|complet|regulier|constructeur)|historique (?:complet|limpide|clair)"),
            (.engineReplaced, "(?:moteur|boite|distribution|embrayage|courroie|chaine)[^\\n]{0,24}(?:neuf|neuve|refaite?|changee?|remplacee?|fait(?:e)?)\\b"),
            (.damaged, "(?<!non |pas |jamais )(?<!non-)accidentee?(?![a-z])|epave"),
            (.onBehalf, "depot[- ]vente|pour le compte d'un client"),
        ],
        sellerLabel: "vendeur|vendu par|garage|sarl|sas|auto(?:mobiles?)?",
        privately: "particulier|(?:je|on) vends?|ma voiture|ma fille|mon fils|mon mari|ma femme|cause (?:double|changement|depart)",
        trade: "automobiles|motors|concession|sarl|sasu|professionnel|achats? et ventes?|mandataire|reprise possible|notre garage",
        tradeName: "garage|auto|automobiles?|motors?|cars?|concession|sarl|sasu?")

    // MARK: Anglais (Royaume-Uni)

    static let english = Words(
        lang: .en,
        marks: "the|and|with|miles|mileage|petrol|gearbox|owners?|seller|year|service history|mot|automatic|manual|deposit|selling|call|condition|price|private|dealer|ago|registered|doors|engine",
        others: "similar (?:ads|cars|vehicles|listings)|more (?:from this seller|like this)|you (?:may|might) also like|related (?:ads|searches)|other ads from|recommended for you",
        deposit: "(?<!no )(?<!low )(?<!zero )(?<!0 )deposit|holding fee|to (?:hold|reserve|secure) (?:it|the (?:car|vehicle))|reservation fee|reserve (?:it |this |online )?(?:for|with) (?:just |only )?£",
        notPrice: "£ ?[\\d,.]+ ?pm(?![a-z])|per month|/ ?month|a month|pcm|p/m\\b|monthly|(?<![a-z])(?:apr|pcp|rrp)(?![a-z])|admin fee|delivery|when new|new price|cost new|list price|road tax|(?<![a-z])tax(?![a-z])|insurance|save £|was £|spent|worth of|in extras",
        priceLabel: "(?:asking )?price",
        distanceLabel: "mileage|odometer|(?<![a-z])miles",
        past: "(?<![a-z])(?:at|every|last|within|around|next|until|for the last|done at|changed at)",
        yearLabel: "(?:year(?: of (?:manufacture|registration))?|model year|first registered|registered|registration date|date of (?:first )?registration|reg(?: date| year)?)",
        warranty: "(?:warranty|guarantee)[^\\d\\n]{0,14}(\\d{1,2}) ?(months?|mths?|years?|yrs?)|(\\d{1,2}) ?(months?|mths?|years?|yrs?)'?[ -](?:(?!mot)[a-z]+ )?(?:warranty|guarantee)",
        fuels: [(.hybride, "hybrid|plug-in|" + hybridNames),
                (.diesel, "(?<![a-z])(?:diesel|" + dieselNames + ")(?![a-z])"),
                (.essence, "(?<![a-z])(?:petrol|unleaded|" + petrolNames + ")(?![a-z])"),
                (.electrique, "(?:fully|100 ?%|pure|all|battery)[ -]?electric|(?:fuel(?: type)?|engine) ?:? ?electric|^electric$|electric (?:car|vehicle)"),
                (.gpl, "(?<![a-z])(?:lpg|bi-?fuel|dual fuel)(?![a-z])")],
        automatic: "(?<![a-z])(?:automatic|auto (?:gear)?box|semi-auto|self-shift|" + boxNames + ")(?![a-z])",
        manual: "(?<![a-z])(?:manual|[56][- ]speed man)(?![a-z])",
        notBox: "climate|air ?con|lights?|headl|wiper|brake|parking|tailgate|boot|doors? |dimming|start|service manual|owner'?s manual|handbook|mirror|seats?",
        clues: [
            (.deposit, "deposit (?:required|needed|secures|must|to (?:secure|hold|reserve))|(?:secure|reserve|hold)[^\\n]{0,20} with (?:a )?deposit|(?:no viewings?|not hold)[^\\n]{0,16} without (?:a )?deposit"),
            (.installments, "instal?ments|pay (?:weekly|monthly)|payment plan|pay in \\d"),
            (.onlyMessages, "whats ?app only|only (?:by |on |via |through )?(?:whats ?app|text|messenger|message|email)|(?:text|message|email)s? only|no calls|telegram|(?<![a-z])(?:dm|pm|inbox) (?:me|us)"),
            (.urgency, "must go|must be sold|quick sale|first to (?:see|view) will buy|first come|urgent|(?:won'?t|will not) (?:be around|last|hang about) ?(?:long)?|don'?t miss|needs? gone|hurry|grab a bargain|today only"),
            (.noInspection, "(?<![a-z])(?:no|without|needs(?: an?| new)?) mot(?![a-z])|mot (?:has )?(?:expired|failed|failure|ran out|run out)|failed (?:its |the )?mot|(?<![a-z])sorn(?![a-z])"),
            (.inspection, "(?<![a-z])mot(?:'?d)?(?![a-z])"),
            (.asIs, "spares? ?(?:or|and|&|/) ?repairs?|non[- ]?runner|(?:not|doesn'?t) (?:run|start|drive)|engine (?:blown|gone|failure|knock|seized)|head ?gasket (?:gone|blown|issue)|for parts|(?:gearbox|clutch) (?:gone|slipping|fault)|needs (?:a )?(?:new |replacement )?(?:engine|gearbox|clutch)"),
            (.noWarranty, "sold as (?:seen|is)|no (?:warranty|returns|refunds|guarantees?)|trade sale"),
            (.paperwork, "(?:no|without|lost|missing) (?:the )?(?:v5c?|log ?book|documents|paperwork)|(?:v5c?|log ?book) (?:is )?(?:missing|lost|not (?:present|here|available)|applied for|to follow|in the post)"),
            (.export, "export only|for export|trade (?:only|buyers only)|sold to trade"),
            (.imported, "(?<!not an )(?<!not )(?<![a-z])import(?:ed)?(?![a-z])|(?<![a-z])jdm(?![a-z])|left[- ]hand drive|(?<![a-z])lhd(?![a-z])"),
            (.invoices, "service history|(?<![a-z])s/hist|(?<![a-z])(?:fsh|fdsh|pdsh)(?![a-z])|service (?:book|record|stamps?)|(?:recently|just|fully|regularly) serviced|receipts|invoices"),
            (.engineReplaced, "(?:new|replacement|reconditioned|rebuilt) (?:engine|gearbox|clutch|timing (?:belt|chain)|cam ?belt|wet belt)|(?:engine|gearbox|clutch|timing (?:belt|chain)|cam ?belt|wet belt)[^\\n]{0,24}(?:replaced|changed|done|renewed)\\b"),
            (.damaged, "(?<!no )(?<!not )(?<!not a )(?<!never )(?<!non )(?<![a-z])(?:cat(?:egory)? ?[abcdsn](?![a-z0-9])|writ(?:e|ten)[- ]?off|insurance loss|salvage|accident damaged?|repairable)"),
            (.finance, "(?:outstanding|still on|existing|settle(?: the)?|remaining) finance|finance (?:outstanding|to (?:be )?(?:settled|cleared|paid))|(?<![a-z])on finance(?![a-z])"),
            (.onBehalf, "on behalf of|selling (?:this |it )?for (?:a |my )(?:friend|mate|client|customer|relative)"),
        ],
        sellerLabel: "seller|sold by|dealer|garage|motors",
        privately: "private (?:seller|sale|advert)|seller type ?[|:]? ?private|(?<![a-z])(?:i am|i'm|we are|we're) selling|(?<!you )selling (?:my|our|due|because|as i)|(?<![a-z])my (?:car|wife|husband|daughter|son|mum|dad)",
        trade: "(?<=\\n|\\| )(?:dealer|trade)(?= ?(?:$|[|\\n]))|trade seller|seller type ?[|:]? ?trade|(?:car|vehicle) (?:sales|centre|supermarket)|dealership|(?<![a-z])(?:ltd|limited|plc)(?![a-z])|part[- ]ex(?:change)?|(?<![a-z])px welcome|finance available|our (?:showroom|garage|forecourt)|fca",
        tradeName: "garage|autos?|motors?|cars?|car sales|ltd|limited|vehicles?|automotive|dealership")

    // MARK: Allemand (Allemagne)

    static let german = Words(
        lang: .de,
        marks: "und|mit|der|das|ist|ein|eine|kilometerstand|erstzulassung|getriebe|schaltgetriebe|benzin|anbieter|fahrzeug|automatik|privat|handler|verkaufe|gepflegt|tuv|nicht|sehr|preis|leistung|kraftstoff|kraftstoffart|anzahlung|zustand|unfallfrei|fahrzeughalter|scheckheft|vor \\d+ tagen",
        others: "(?:ahnliche|weitere|andere) (?:anzeigen|fahrzeuge|angebote|inserate)|das konnte dich auch interessieren|auch interessant|alternative modelle|empfohlene autos|ahnliche ergebnisse|(?:^|\\| )gesponsert|mehr vom (?:anbieter|handler|verkaufer)",
        deposit: "(?<!ohne )(?<!keine )anzahlung|reservierungs?(?:gebuhr|betrag)?|reservieren|kaution|vorkasse|vorauszahlung",
        notPrice: "/ ?monat|pro monat|monatlich|mtl\\.?|(?<![a-z])raten?(?![a-z])|finanzierung|leasing|neupreis|uvp|(?<![a-z])np(?![a-z])|statt|versicherung|steuer|uberfuhrung|zulassungskosten|lieferung|gebuhr|investiert",
        priceLabel: "(?:preis|festpreis|vb|vhb)",
        distanceLabel: "kilometerstand|laufleistung|km-?stand|tachostand",
        past: "(?<![a-z])(?:bei|alle|ab|nach|letzte[rn]? service|vor)",
        yearLabel: "(?:erstzulassung|(?<![a-z])ez|baujahr|(?<![a-z])bj\\.?|modelljahr)",
        warranty: "(?:garantie|gewahrleistung)[^\\d\\n]{0,14}(\\d{1,2}) ?(monate?n?|jahre?n?)|(\\d{1,2}) ?(monate?|jahre?)[ -](?:[a-z-]+ )?(?:garantie|gewahrleistung|gebrauchtwagen-?garantie)",
        fuels: [(.hybride, "hybrid|plug-in|" + hybridNames),
                (.diesel, "(?<![a-z])(?:diesel(?:motor|fahrzeug)?|" + dieselNames + ")(?![a-z])"),
                (.essence, "(?<![a-z])(?:benzin(?:er|motor)?|super(?: plus| e10| e5| bleifrei)|ottomotor|" + petrolNames + ")(?![a-z])"),
                (.electrique, "(?:voll|rein)[ -]?elektrisch|(?:kraftstoff(?:art)?|antrieb|motor) ?:? ?elektro|^elektro$|elektro(?:auto|fahrzeug)"),
                (.gpl, "(?<![a-z])(?:autogas|lpg|gasanlage)(?![a-z])")],
        automatic: "(?<![a-z-])(?:automatik(?:getriebe)?|automatisch|halbautomatik|" + boxNames + ")(?![a-z])",
        manual: "(?<![a-z])(?:schaltgetriebe|handschaltung|schaltwagen|handschalter|manuell(?:es getriebe)?|[56][- ]gang(?![- ]?(?:auto|dsg)))(?![a-z])",
        notBox: "klima|licht|scheinwerfer|wischer|bremse|park|heckklappe|kofferraum|(?<![a-z])(?:schiebe|heck|fahrer)?tur(?:en)?\\b|spiegel|abblend|start|sitz",
        clues: [
            (.deposit, "(?:nur|erst) (?:mit|gegen|nach) anzahlung|ohne anzahlung (?:keine|kein|nicht)|anzahlung (?:erforderlich|notig|notwendig)|reservier\\w* (?:nur )?(?:mit|gegen|nach) anzahlung"),
            (.installments, "ratenzahlung|ratenkauf|in raten"),
            (.onlyMessages, "nur (?:per |uber |via )?(?:whats ?app|nachricht|sms|e-?mail|kleinanzeigen)|keine anrufe|telegram|(?<![a-z])(?:per|via) pn(?![a-z])|privatnachricht"),
            (.urgency, "muss (?:schnell )?weg|schnell sein|(?<![a-z])eilt(?![a-z])|dringend|nur heute|wer zuerst kommt|(?<!kein )notverkauf|schnappchen|muss schnell"),
            (.noInspection, "(?:ohne|kein(?:en)?) (?:gultige[nr]? )?(?:neuer |neuen )?(?:tuv|hu\\b|hauptuntersuchung)|(?:tuv|hu)(?:/au)? (?:ist |war )?(?:abgelaufen|fallig|uberfallig)"),
            (.inspection, "(?<![a-z])(?:tuv|hu|hauptuntersuchung|dekra)(?![a-z])"),
            (.asIs, "bastler|motorschaden|getriebeschaden|nicht fahrbereit|ersatzteil(?:spender|trager)|fur teile|zum ausschlachten|(?:motor|getriebe|turbo) (?:ist )?(?:defekt|kaputt)"),
            (.noWarranty, "(?:gekauft )?wie gesehen|keine? (?:garantie|gewahrleistung|sachmangelhaftung|rucknahme)|ohne (?:garantie|gewahrleistung)|ausschluss (?:der|jeglicher|jeder) (?:gewahrleistung|sachmangelhaftung|garantie)"),
            (.paperwork, "ohne (?:papiere|(?:fahrzeug)?brief|(?:fahrzeug)?schein)|keine papiere|(?:papiere|(?:fahrzeug)?brief|(?:fahrzeug)?schein) (?:fehlt|fehlen|verloren|nicht (?:vorhanden|da))"),
            (.export, "nur (?:fur |an )?(?:den )?(?:export|handler|gewerbe)|export(?:fahrzeug|auto)|verkauf nur an (?:handler|gewerbe)"),
            (.imported, "(?<![a-z])(?<!kein )(?:re-?|eu-?|us-?)?import(?:fahrzeug|iert|auto)?(?![a-z])|eu-?(?:fahrzeug|neuwagen)"),
            (.invoices, "(?<!kein )(?<!ohne )scheckheft(?! (?:ist )?(?:nicht|fehlt))|serviceheft|rechnungen|luckenlos|servicegepflegt"),
            (.engineReplaced, "austauschmotor|(?:motor|getriebe|zahnriemen|steuerkette|kupplung)[^\\n]{0,24}(?:neu|gewechselt|ersetzt|erneuert|uberholt|gemacht)\\b|neue[rn]? (?:motor|zahnriemen|kupplung|steuerkette)"),
            (.damaged, "(?<!kein )(?<!keine )(?<!ohne )(?<![a-z])(?:unfall(?:wagen|auto|fahrzeug|schaden)|totalschaden|hagelschaden|vorschaden)|nicht unfallfrei|(?<!un)beschadigtes fahrzeug|reparierter? unfall"),
            (.onBehalf, "im (?:kunden)?auftrag|kundenauftrag|(?<![a-z])vermittlung(?![a-z])|kommission"),
        ],
        sellerLabel: "anbieter|verkaufer|verkauft von|autohaus|autohandel|kfz|automobile",
        privately: "privatanbieter|privatverkauf|privater? (?:anbieter|nutzer|verkauf)|von privat|(?<![a-z])(?:ich|wir) verkaufen?|verkaufe (?:mein|unser|hier mein)",
        trade: "(?<![a-z])handler(?![a-z])|autohaus|autohandel|(?<![a-z])(?:gmbh|ug|e\\.?k\\.?)(?![a-z])|gewerblich|impressum|inzahlungnahme|ust-?id|mwst\\.? ausweisbar",
        tradeName: "autohaus|auto|autos|automobile|autohandel|kfz|gmbh|motors?|cars?|fahrzeuge|autocenter|autowelt")

    // MARK: Néerlandais (Belgique)

    static let dutch = Words(
        lang: .nl,
        marks: "het|een|van|met|kilometerstand|bouwjaar|benzine|brandstof|transmissie|verkoper|wagen|handgeschakeld|te koop|voor|niet|goede|staat|gekeurd|automaat|prijs|handelaar|onderhoud|voorschot|vermogen|inschrijving|geleden|deuren|schakelgetriebe",
        others: "(?:vergelijkbare|soortgelijke|andere|gelijkaardige) (?:zoekertjes|advertenties|wagens|auto's|voertuigen)|meer van deze (?:verkoper|adverteerder)|misschien ook interessant|bekijk ook|anderen bekeken ook",
        deposit: "(?<!geen )(?<!zonder )(?:voorschot|aanbetaling)|waarborgsom|reservatie|reserveren|reserveringskosten|vooruitbetal",
        notPrice: "/ ?maand|per maand|p/?m\\b|maandelijks|maandbedrag|financiering|leasing|nieuwprijs|cataloguswaarde|catalogusprijs|i\\.?p\\.?v|in plaats van|verzekering|belasting|(?<![a-z])biv(?![a-z])|levering|kosten|geinvesteerd",
        priceLabel: "(?:vraag|vaste )?prijs",
        distanceLabel: "kilometerstand|km-?stand|tellerstand|kilometers",
        past: "(?<![a-z])(?:op|bij|elke|om de|rond|na|sinds)",
        yearLabel: "(?:bouwjaar|(?<![a-z])bj\\.?|(?:eerste|1e|1ste|1ere) (?:inschrijving|registratie|toelating|ingebruikname|inverkeerstelling)|(?<![a-z])jaar)",
        warranty: "(?:garantie|waarborg)[^\\d\\n]{0,14}(\\d{1,2}) ?(maanden|maand|mnd|jaar)|(\\d{1,2}) ?(maanden|maand|mnd|jaar) (?:[a-z-]+ )?(?:garantie|waarborg)(?!som)",
        fuels: [(.hybride, "hybrid|plug-in|" + hybridNames),
                (.diesel, "(?<![a-z])(?:diesel(?:motor)?|" + dieselNames + ")(?![a-z])"),
                (.essence, "(?<![a-z])(?:benzine(?:motor)?|" + petrolNames + ")(?![a-z])"),
                (.electrique, "(?:vol(?:ledig)?|100 ?%)[ -]?elektrisch|(?:brandstof|motor) ?:? ?elektri(?:sch|citeit)|^elektrisch$"),
                (.gpl, "(?<![a-z])(?:lpg|autogas)(?![a-z])")],
        automatic: "(?<![a-z-])(?:automaat|automatisch(?:e (?:versnellings)?bak)?|automatische transmissie|halfautomaat|" + boxNames + ")(?![a-z])",
        manual: "(?<![a-z])(?:handgeschakeld|manueel|manuele (?:versnellings)?bak|handmatig|schakelbak|schakelwagen)(?![a-z])",
        notBox: "airco|klimaat|licht|lamp|wisser|rem\\b|park|koffer|deur|spiegel|dimmend|start|zetel|stoel",
        clues: [
            (.deposit, "(?:enkel|alleen|pas) (?:met|na|tegen|mits) (?:een )?voorschot|zonder voorschot (?:geen|niet)|voorschot (?:verplicht|vereist|nodig|gevraagd)|reserve\\w* (?:met|na|mits|tegen) (?:een )?voorschot"),
            (.installments, "in schijven|(?<!\\d)\\d ?keer (?:mogelijk|betal|zonder)|betal\\w* in \\d ?keer|afbetaling|in termijnen|gespreide? betal"),
            (.onlyMessages, "(?:enkel|alleen) (?:via |per )?(?:whats ?app|bericht|sms|messenger|e-?mail)|niet bellen|telegram|(?<![a-z])(?:stuur|via) (?:een )?pb(?![a-z])|prive ?bericht"),
            (.urgency, "moet (?:nu |snel )?weg|snel weg|dringend|eerste koper|wie eerst komt|nu of nooit|snelle verkoop|wees er snel bij|koopje|enkel vandaag"),
            (.noInspection, "(?:zonder|geen) (?:technische )?(?:keuring|apk)|(?:niet|on) ?gekeurd|keuring (?:is )?(?:verlopen|vervallen)|afgekeurd|zelf (?:te )?keuren"),
            (.inspection, "gekeurd|keuring|(?<![a-z])apk(?![a-z])"),
            (.asIs, "voor (?:onderdelen|hobbyist|liefhebber-knutselaar)|motorschade|(?:motor|versnellingsbak|bak|turbo) (?:is )?(?:kapot|defect|stuk)|defecte (?:motor|versnellingsbak)|niet rijdend|rijdt niet|opknapper|klusauto"),
            (.noWarranty, "(?:zonder|geen) (?:garantie|waarborg)|(?<![a-z])zo mee(?:nemen| te nemen)?(?![a-z])|in de staat (?:waarin|zoals)|zoals (?:hij|ze|gezien) ?(?:is|staat)?|verkocht in (?:zijn )?(?:huidige )?staat"),
            (.paperwork, "(?:zonder|geen) (?:papieren|boorddocumenten|documenten|inschrijvingsbewijs|kentekenbewijs|car-?pass)"),
            (.export, "(?:enkel|alleen) (?:voor )?(?:de )?(?:export|handel(?:aars?)?)|voor (?:de )?(?:export|handelaars?)|handelaars? of export|export of handel"),
            (.imported, "(?<![a-z])(?<!geen )(?:ge)?import(?:eerd|wagen|auto)?(?![a-z])|ingevoerd|(?:komt|afkomstig|herkomst) (?:uit )?(?:duitsland|frankrijk|italie|nederland|spanje)"),
            (.invoices, "onderhoudsboek|onderhoudshistori|volledige histori|facturen|dealer ?onderhouden|onderhoudsfacturen"),
            (.engineReplaced, "(?:motor|versnellingsbak|distributie(?:riem|ketting)?|koppeling)[^\\n]{0,24}(?:nieuw|vervangen|vernieuwd|gereviseerd)\\b|nieuwe (?:distributieriem|koppeling|motor)"),
            (.damaged, "(?<!geen )(?<!zonder )(?<!nooit )(?<![a-z])(?:ongeval(?:wagen|schade|auto)|schade(?:wagen|auto)|total ?loss|hagelschade)"),
            (.onBehalf, "in (?:opdracht van|consignatie)|voor rekening van"),
        ],
        sellerLabel: "verkoper|verkocht door|aangeboden door|garage|autobedrijf|autohandel",
        privately: "particulier(?:e verkoper)?|ik verkoop|(?<![a-z])mijn (?:auto|wagen|vrouw|man|dochter|zoon)|wegens (?:aankoop|omstandigheden|verhuis)",
        trade: "handelaar|autohandel|autobedrijf|garage|(?<![a-z])(?:bv|bvba|nv|srl)(?![a-z])|overname mogelijk|btw-?wagen|showroom",
        tradeName: "garage|auto|auto's|autobedrijf|autohandel|motors?|cars?|bv|bvba|nv|wagens")
}
