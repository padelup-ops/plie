import SwiftUI

// MARK: - Les jeux d'Origamo
//
// Une seule liste décrit chaque jeu : son nom, ses couleurs, comment tenir le Duo,
// et le mode d'emploi affiché à la première partie (et avec le bouton « ? »).

enum Posture {
    /// On plie et déplie la charnière pour jouer.
    case fold
    /// Duo plié à 90°, posé sur la table : une moitié debout, une moitié à plat.
    case lShape
    /// Duo ouvert à plat sur la table.
    case flat
    /// On passe de l'écran intérieur à l'écran extérieur, et retour.
    case openClose
    /// On commence Duo fermé, et il faut l'ouvrir pour jouer.
    case closedOpen
    /// Tenu ouvert comme un livre, l'écran extérieur tourné vers les autres.
    case book
    /// Duo fermé : l'écran extérieur.
    case closed
    /// Debout au bout de la pièce, face aux joueurs.
    case standing
    /// Fermé, tenu sur le front, l'écran extérieur vers les amis.
    case forehead

    var label: String {
        switch self {
        case .fold: return L("Se joue en pliant")
        case .lShape: return L("Plié en L")
        case .flat: return L("À plat")
        case .openClose: return L("Ouvert puis fermé")
        case .closedOpen: return L("Fermé, puis on ouvre")
        case .book: return L("Comme un livre")
        case .closed: return L("Fermé")
        case .standing: return L("Debout, face aux joueurs")
        case .forehead: return L("Fermé, sur le front")
        }
    }
}

enum HubFilter: String, CaseIterable, Identifiable {
    case all, twoScreens, solo, duo, family, kids

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return L("Tous")
        case .twoScreens: return L("Deux écrans")
        case .solo: return L("Seul")
        case .duo: return L("À deux")
        case .family: return L("En famille")
        case .kids: return L("Enfants")
        }
    }

    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2.fill"
        case .twoScreens: return "rectangle.on.rectangle"
        case .solo: return "person.fill"
        case .duo: return "person.2.fill"
        case .family: return "person.3.fill"
        case .kids: return "graduationcap.fill"
        }
    }
}

struct HowToStep: Identifiable {
    let id = UUID()
    let symbol: String
    let text: String
}

enum GameID: String, CaseIterable, Identifiable {
    case tape, duels, mots, chifoumi, doigts, sourire
    case boite, croco, bonneteau, coupDoeil, bombe, dessine, pliou, luciole
    case briques, morpion, puissance, rayon, bascule, billard, airHockey, filet, chess, draughts, ecole, piano, soleil, ferme, cascade, bataille, carres, mines, peche, golf, comete, sisyphe

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tape: return L("TAPE-TAPE")
        case .duels: return L("DUELS")
        case .mots: return L("MOTS INTERDITS")
        case .chifoumi: return L("CHIFOUMI")
        case .doigts: return L("CALCUL AUX DOIGTS")
        case .sourire: return L("PAS DE SOURIRE !")
        case .boite: return L("LA BOÎTE")
        case .briques: return L("CASSE-BRIQUES")
        case .bonneteau: return L("BONNETEAU")
        case .morpion: return L("MORPION")
        case .puissance: return L("PUISSANCE 4")
        case .croco: return L("CROCO")
        case .coupDoeil: return L("COUP D'ŒIL")
        case .bombe: return L("BOMBE")
        case .dessine: return L("DESSINE-MOI")
        case .pliou: return L("PLIOU")
        case .rayon: return L("RAYON")
        case .bascule: return L("BASCULE")
        case .filet: return L("FILET")
        case .airHockey: return L("AIR HOCKEY")
        case .billard: return L("BILLARD")
        case .chess: return L("ÉCHECS")
        case .draughts: return L("DAMES")
        case .luciole: return L("LUCIOLE")
        case .ecole: return L("ÉCOLE")
        case .piano: return L("PIANO")
        case .soleil: return L("1, 2, 3… SOLEIL !")
        case .ferme: return L("FERME")
        case .cascade: return L("CASCADE")
        case .bataille: return L("BATAILLE NAVALE")
        case .carres: return L("CARRÉS")
        case .mines: return L("DÉMINEUR")
        case .peche: return L("PÊCHE")
        case .golf: return L("MINIGOLF")
        case .comete: return L("COMÈTE")
        case .sisyphe: return L("SISYPHE")
        }
    }

    /// Une phrase courte pour la vignette de l'accueil.
    var tagline: String {
        switch self {
        case .tape: return L("Qui tape le plus vite ?")
        case .duels: return L("10 mini-duels express, face à face")
        case .mots: return L("Fais deviner sans dire les mots interdits")
        case .chifoumi: return L("En face, on joue avec sa main, sans toucher")
        case .doigts: return L("Le calcul dehors, la réponse avec les doigts")
        case .sourire: return L("Fais-le craquer : la caméra guette le sourire")
        case .boite: return L("Fermée, l'indice. Ouverte, la serrure.")
        case .briques: return L("Le mur debout, la raquette à plat")
        case .bonneteau: return L("Suis la boule… sur l'autre écran")
        case .morpion: return L("Classique ou super morpion, en néon")
        case .puissance: return L("La grille debout, tu lâches le jeton")
        case .croco: return L("Le Duo est sa gueule : quelle dent mord ?")
        case .coupDoeil: return L("Regarde dedans, réponds dehors")
        case .bombe: return L("Passe le Duo avant le BOUM !")
        case .dessine: return L("Tu dessines dedans, ils devinent dehors")
        case .pliou: return L("Ta bête en papier dort quand tu fermes")
        case .rayon: return L("Plie pour viser le laser")
        case .bascule: return L("Le pli règle le tremplin")
        case .filet: return L("Ping-pong, la charnière est le filet")
        case .airHockey: return L("Le palet fuse d'un bout à l'autre")
        case .billard: return L("Une vraie table sur tout l'écran")
        case .chess: return L("Face à face, ou contre l'ordi")
        case .draughts: return L("100 cases, rafles et dames volantes")
        case .luciole: return L("Ferme le Duo pour entrer dans la grotte")
        case .ecole: return L("Le tableau en haut, l'ardoise en bas")
        case .piano: return L("Le clavier à plat, la partition debout")
        case .soleil: return L("Le téléphone fait l'arbitre")
        case .ferme: return L("Ferme le Duo, ta plante pousse")
        case .cascade: return L("Les pièces tombent, le plateau pousse")
        case .bataille: return L("Ferme le Duo pour cacher ta flotte")
        case .carres: return L("Ferme un carré, il est à toi")
        case .mines: return L("Plie un peu pour poser un drapeau")
        case .peche: return L("La charnière est la ligne de l'eau")
        case .golf: return L("Plie le Duo : le terrain penche")
        case .comete: return L("Plie à moitié : bombe !")
        case .sisyphe: return L("Tu es la colline")
        }
    }

    var color: Color {
        switch self {
        case .tape: return Theme.tape
        case .duels: return Theme.duels
        case .mots: return Theme.mots
        case .chifoumi: return Theme.chifoumi
        case .doigts: return Theme.doigts
        case .sourire: return Theme.sourire
        case .boite: return Theme.boite
        case .briques: return Theme.briques
        case .bonneteau: return Theme.bonneteau
        case .morpion: return Theme.morpion
        case .puissance: return Theme.puissance
        case .croco: return Theme.croco
        case .coupDoeil: return Theme.oeil
        case .bombe: return Theme.bombe
        case .dessine: return Theme.dessine
        case .pliou: return Theme.pliou
        case .rayon: return Color(hex: 0x3DE0FF)
        case .bascule: return Color(hex: 0x8BDB4F)
        case .filet: return Color(hex: 0x5B8CFF)
        case .airHockey: return Color(hex: 0xFF5C8A)
        case .billard: return Color(hex: 0x2FD08C)
        case .chess: return Color(hex: 0xE9B872)
        case .draughts: return Color(hex: 0xFF8A5C)
        case .luciole: return Color(hex: 0xC6F25A)
        case .ecole: return Color(hex: 0xFFD84D)
        case .piano: return Color(hex: 0xC59BFF)
        case .soleil: return Color(hex: 0xFF8A2F)
        case .ferme: return Color(hex: 0x5FD3A0)
        case .cascade: return Theme.cascade
        case .bataille: return Theme.bataille
        case .carres: return Theme.carres
        case .mines: return Theme.mines
        case .peche: return Theme.peche
        case .golf: return Theme.golf
        case .comete: return Theme.comete
        case .sisyphe: return Theme.sisyphe
        }
    }

    var symbol: String {
        switch self {
        case .tape: return "hand.tap.fill"
        case .duels: return "bolt.fill"
        case .mots: return "text.bubble.fill"
        case .chifoumi: return "hand.raised.fill"
        case .doigts: return "hand.raised.fingers.spread.fill"
        case .sourire: return "face.smiling.inverse"
        case .boite: return "shippingbox.fill"
        case .briques: return "square.grid.3x2.fill"
        case .bonneteau: return "eyes"
        case .morpion: return "number"
        case .puissance: return "circle.grid.3x3.fill"
        case .croco: return "lizard.fill"
        case .coupDoeil: return "eye.fill"
        case .bombe: return "flame.fill"
        case .dessine: return "scribble.variable"
        case .pliou: return "pawprint.fill"
        case .rayon: return "light.beacon.max.fill"
        case .bascule: return "arrow.up.right.circle.fill"
        case .filet: return "figure.table.tennis"
        case .airHockey: return "circle.circle.fill"
        case .billard: return "circle.grid.cross.fill"
        case .chess: return "crown.fill"
        case .draughts: return "circle.grid.2x2.fill"
        case .luciole: return "sparkles"
        case .ecole: return "pencil.and.scribble"
        case .piano: return "pianokeys"
        case .soleil: return "sun.max.fill"
        case .ferme: return "leaf.fill"
        case .cascade: return "dollarsign.circle.fill"
        case .bataille: return "scope"
        case .carres: return "square.grid.3x3.square"
        case .mines: return "flag.fill"
        case .peche: return "fish.fill"
        case .golf: return "figure.golf"
        case .comete: return "moon.stars.fill"
        case .sisyphe: return "mountain.2.fill"
        }
    }

    var posture: Posture {
        switch self {
        case .boite, .croco: return .closedOpen
        case .duels, .tape: return .flat
        case .mots: return .book
        case .coupDoeil, .bombe, .pliou, .luciole: return .openClose
        case .dessine, .bonneteau, .chifoumi, .doigts, .sourire: return .book
        case .rayon, .bascule, .mines, .golf, .comete, .sisyphe: return .fold
        case .bataille: return .openClose
        case .filet, .ecole, .piano, .puissance, .briques, .cascade, .peche: return .lShape
        case .airHockey, .billard, .chess, .draughts, .morpion, .carres: return .flat
        case .soleil: return .standing
        case .ferme: return .closed
        }
    }

    var players: String {
        switch self {
        case .boite, .coupDoeil, .pliou, .rayon, .bascule, .luciole, .piano, .ferme, .briques, .cascade, .mines, .peche, .comete, .sisyphe: return L("Seul")
        case .croco: return L("1 à 6 joueurs")
        case .duels, .tape: return L("2 joueurs")
        case .chifoumi: return L("1 ou 2 joueurs")
        case .doigts: return L("Dès 4 ans")
        case .sourire: return L("2 joueurs et plus")
        case .mots: return L("4 joueurs et plus")
        case .bombe: return L("3 à 8 joueurs")
        case .dessine: return L("3 joueurs et plus")
        case .filet: return L("Contre l'ordi")
        case .airHockey, .billard, .chess, .draughts, .morpion, .puissance, .bonneteau, .bataille, .carres, .golf: return L("1 ou 2 joueurs")
        case .ecole: return L("Dès 4 ans")
        case .soleil: return L("2 joueurs et plus")
        }
    }

    var filters: Set<HubFilter> {
        switch self {
        case .boite, .coupDoeil, .pliou: return [.twoScreens, .solo, .kids]
        case .croco: return [.twoScreens, .family, .kids, .solo]
        case .duels, .tape: return [.duo, .family, .kids]
        case .mots: return [.twoScreens, .family]
        case .chifoumi: return [.twoScreens, .duo, .solo, .family, .kids]
        case .doigts: return [.twoScreens, .kids, .solo]
        case .sourire: return [.twoScreens, .duo, .family]
        case .briques: return [.solo, .kids]
        case .bonneteau: return [.twoScreens, .duo, .solo, .family]
        case .morpion, .puissance: return [.solo, .duo, .family, .kids]
        case .bataille: return [.twoScreens, .solo, .duo, .family]
        case .carres: return [.solo, .duo, .family, .kids]
        case .mines: return [.solo, .kids]
        case .peche: return [.twoScreens, .solo, .kids]
        case .golf: return [.solo, .duo, .family, .kids]
        case .comete: return [.solo]
        case .sisyphe: return [.solo, .kids]
        case .bombe, .dessine: return [.twoScreens, .family]
        case .luciole: return [.twoScreens, .solo, .kids]
        case .rayon, .bascule: return [.solo, .kids]
        case .filet: return [.solo]
        case .airHockey, .billard: return [.solo, .duo, .family]
        case .chess, .draughts: return [.solo, .duo]
        case .ecole: return [.kids, .solo]
        case .piano: return [.solo, .kids]
        case .soleil: return [.family, .kids]
        case .ferme: return [.twoScreens, .solo]
        case .cascade: return [.twoScreens, .solo]
        }
    }

    /// Vrai si le jeu est aussi bien sur un iPhone sans charnière ; faux s'il est pensé pour le Duo
    /// (il reste jouable au doigt partout).
    var playsEverywhere: Bool {
        switch self {
        case .boite, .coupDoeil, .pliou, .luciole, .ferme, .rayon, .bascule, .sisyphe: return false
        default: return true
        }
    }

    var route: Route {
        switch self {
        case .tape: return .tape
        case .duels: return .duels
        case .mots: return .mots
        case .chifoumi: return .chifoumi
        case .doigts: return .doigts
        case .sourire: return .sourire
        case .boite: return .boite
        case .croco: return .croco
        case .briques: return .briques
        case .bonneteau: return .bonneteau
        case .morpion: return .morpion
        case .puissance: return .puissance
        case .coupDoeil: return .coupDoeil
        case .bombe: return .bombe
        case .dessine: return .dessine
        case .pliou: return .pliou
        case .rayon: return .rayonLevels
        case .bascule: return .basculeLevels
        case .filet: return .filet
        case .airHockey: return .airHockey
        case .billard: return .billard
        case .chess: return .chess
        case .draughts: return .draughts
        case .luciole: return .luciole
        case .ecole: return .ecole
        case .piano: return .piano
        case .soleil: return .soleil
        case .ferme: return .ferme
        case .cascade: return .cascade
        case .bataille: return .bataille
        case .carres: return .carres
        case .mines: return .mines
        case .peche: return .peche
        case .golf: return .golf
        case .comete: return .comete
        case .sisyphe: return .sisyphe
        }
    }

    /// Le jeu qui correspond à un écran de l'app (pour le mode d'emploi).
    static func of(_ route: Route) -> GameID? {
        switch route {
        case .hub: return nil
        case .tape: return .tape
        case .duels: return .duels
        case .mots: return .mots
        case .chifoumi: return .chifoumi
        case .doigts: return .doigts
        case .sourire: return .sourire
        case .boite: return .boite
        case .croco: return .croco
        case .briques: return .briques
        case .bonneteau: return .bonneteau
        case .morpion: return .morpion
        case .puissance: return .puissance
        case .coupDoeil: return .coupDoeil
        case .bombe: return .bombe
        case .dessine: return .dessine
        case .pliou: return .pliou
        case .rayonLevels, .rayon: return .rayon
        case .basculeLevels, .bascule: return .bascule
        case .filet: return .filet
        case .airHockey: return .airHockey
        case .billard: return .billard
        case .chess: return .chess
        case .draughts: return .draughts
        case .luciole: return .luciole
        case .ecole: return .ecole
        case .piano: return .piano
        case .soleil: return .soleil
        case .ferme: return .ferme
        case .cascade: return .cascade
        case .bataille: return .bataille
        case .carres: return .carres
        case .mines: return .mines
        case .peche: return .peche
        case .golf: return .golf
        case .comete: return .comete
        case .sisyphe: return .sisyphe
        }
    }

    /// Mode d'emploi, étape par étape. `duo` : l'appareil a une charnière.
    func howTo(duo: Bool) -> [HowToStep] {
        switch self {
        case .tape:
            return [
                duo ? HowToStep(symbol: "rectangle.split.1x2.fill", text: L("Déplie le Duo à plat entre vous deux : chacun sa moitié, tournée vers lui."))
                    : HowToStep(symbol: "iphone", text: L("Posez le téléphone à plat entre vous deux : chacun sa moitié.")),
                HowToStep(symbol: "timer", text: L("Choisis la durée : 10, 20 ou 30 secondes.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Au top, tape ta moitié le plus vite possible, avec un ou plusieurs doigts.")),
                HowToStep(symbol: "trophy.fill", text: L("Celui qui a tapé le plus de fois gagne."))
            ]
        case .duels:
            return [
                duo ? HowToStep(symbol: "rectangle.split.1x2.fill", text: L("Déplie le Duo à plat entre vous deux : chacun sa moitié, tournée vers lui."))
                    : HowToStep(symbol: "iphone", text: L("Posez le téléphone à plat entre vous deux : chacun sa moitié.")),
                HowToStep(symbol: "shuffle", text: L("Chaque manche, un mini-duel tiré au hasard : dégainer au signal, tir à la corde, calcul éclair, taupes…")),
                HowToStep(symbol: "text.book.closed.fill", text: L("La règle s'affiche quelques secondes avant chaque duel. Lisez vite !")),
                HowToStep(symbol: "trophy.fill", text: L("Chaque duel gagné rapporte un point. Le premier à 5 points gagne (ou 3, ou 7)."))
            ]
        case .mots:
            return [
                duo ? HowToStep(symbol: "book.fill", text: L("Celui qui fait deviner tient le Duo ouvert comme un livre, l'écran extérieur tourné vers son équipe."))
                    : HowToStep(symbol: "iphone", text: L("Celui qui fait deviner garde l'écran pour lui.")),
                HowToStep(symbol: "xmark.circle.fill", text: L("Fais deviner le mot sans dire les cinq mots interdits, ni le mot lui-même. Pas de geste !")),
                HowToStep(symbol: "checkmark.circle.fill", text: L("« Trouvé ! » : un point, et la caméra prend la photo de ceux qui ont trouvé. « Mot interdit » : un point de moins.")),
                duo ? HowToStep(symbol: "timer", text: L("En face, l'écran extérieur montre le chrono et le score. À la fin du temps, on passe le Duo à l'autre équipe."))
                    : HowToStep(symbol: "timer", text: L("À la fin du chrono, on passe le téléphone à l'autre équipe."))
            ]
        case .chifoumi:
            return [
                duo ? HowToStep(symbol: "book.fill", text: L("À deux : ouvre le Duo comme un livre. Tu tiens l'écran intérieur, l'autre joueur regarde l'écran extérieur, face à la caméra du dos."))
                    : HowToStep(symbol: "person.2.fill", text: L("À deux : tourne le dos du téléphone vers l'autre joueur, face à la caméra.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Toi, tu choisis en secret pierre, feuille ou ciseaux sur ton écran, avant « MI ! ».")),
                HowToStep(symbol: "hand.raised.fill", text: L("En face, on suit « Chi… Fou… MI ! » et on montre sa main à la caméra. Pas besoin de toucher : la caméra lit la main.")),
                HowToStep(symbol: "iphone", text: L("Seul : montre ta main à la caméra de devant, contre le téléphone. Le premier à 3 points gagne (ou 5)."))
            ]
        case .doigts:
            return [
                duo ? HowToStep(symbol: "book.fill", text: L("L'adulte tient le Duo ouvert comme un livre. L'enfant, en face, voit le calcul sur l'écran extérieur."))
                    : HowToStep(symbol: "iphone", text: L("Tourne le dos du téléphone vers l'enfant : il montre ses doigts à la caméra.")),
                HowToStep(symbol: "hand.raised.fingers.spread.fill", text: L("L'enfant répond en levant ses doigts devant la caméra, et les garde levés un instant. Jusqu'à 10 : avec les deux mains.")),
                HowToStep(symbol: "checkmark.circle.fill", text: L("La caméra compte toute seule. Si elle se trompe, l'adulte touche « C'est juste » ou « Passer ».")),
                HowToStep(symbol: "star.fill", text: L("Trois niveaux : compter des dessins, les additions et les soustractions. 10 questions, jusqu'à 3 étoiles."))
            ]
        case .sourire:
            return [
                duo ? HowToStep(symbol: "book.fill", text: L("Ouvre le Duo comme un livre. Le joueur sérieux se place en face, devant la caméra du dos : il voit son chrono sur l'écran extérieur."))
                    : HowToStep(symbol: "iphone", text: L("Tourne le dos du téléphone vers le joueur sérieux : la caméra regarde son visage.")),
                HowToStep(symbol: "face.smiling", text: L("Toi, tu fais le clown : grimaces, blagues, sons rigolos. L'app te donne des idées.")),
                HowToStep(symbol: "camera.fill", text: L("Au premier sourire, la caméra prend une photo et arrête le chrono. Le chrono attend si le visage sort de l'image.")),
                HowToStep(symbol: "trophy.fill", text: L("Chacun son tour. Celui qui tient le plus longtemps sans sourire gagne. 60 secondes : imbattable !"))
            ]
        case .boite:
            return [
                duo ? HowToStep(symbol: "shippingbox.fill", text: L("Ferme ton Duo : c'est une boîte mystère. Sur son couvercle, l'écran extérieur, il y a un indice."))
                    : HowToStep(symbol: "shippingbox.fill", text: L("La boîte est fermée : sur son couvercle, il y a un indice.")),
                duo ? HowToStep(symbol: "book.fill", text: L("Retiens l'indice, puis ouvre le Duo : dedans, la serrure attend le code."))
                    : HowToStep(symbol: "book.fill", text: L("Retiens l'indice, puis touche « Ouvrir la boîte » : dedans, la serrure attend le code.")),
                HowToStep(symbol: "eye.fill", text: L("Tu as oublié ? Referme pour relire le couvercle. Mais chaque coup d'œil en plus coûte une étoile.")),
                HowToStep(symbol: "gift.fill", text: L("Chaque boîte ouverte cache un trésor pour ta collection. Gare aux pièges : codes à l'envers, motifs en miroir…"))
            ]
        case .croco:
            return [
                duo ? HowToStep(symbol: "moon.zzz.fill", text: L("Duo fermé, le croco dort. Ouvre le Duo : tu lui ouvres la gueule !"))
                    : HowToStep(symbol: "lizard.fill", text: L("Le croco ouvre grand la gueule : en haut ses dents du haut, en bas ses dents du bas.")),
                HowToStep(symbol: "hand.point.up.fill", text: L("Chacun son tour, appuie sur une dent. Elle s'enfonce… ouf !")),
                HowToStep(symbol: "exclamationmark.triangle.fill", text: L("Mais une des dents fait mordre le croco : CROC ! Celui qui l'a touchée perd une vie.")),
                HowToStep(symbol: "trophy.fill", text: L("Le dernier qui n'a pas été croqué gagne. Seul : appuie sur un maximum de dents sans te faire croquer."))
            ]
        case .coupDoeil:
            return [
                HowToStep(symbol: "eye.fill", text: L("Une image pleine de détails apparaît : regarde bien, tu n'as que quelques secondes.")),
                duo ? HowToStep(symbol: "rectangle.portrait.on.rectangle.portrait", text: L("Ferme le Duo : l'écran extérieur te pose des questions sur ce que tu as vu."))
                    : HowToStep(symbol: "rectangle.portrait.on.rectangle.portrait", text: L("L'image se cache, et les questions arrivent.")),
                duo ? HowToStep(symbol: "book.fill", text: L("Rouvre le Duo : l'image revient, avec tes bonnes et tes mauvaises réponses."))
                    : HowToStep(symbol: "book.fill", text: L("À la fin, l'image revient avec tes réponses.")),
                HowToStep(symbol: "calendar", text: L("Chaque jour, un défi du jour, le même pour tout le monde. Garde ta série !"))
            ]
        case .bombe:
            return [
                duo ? HowToStep(symbol: "person.3.fill", text: L("Mettez-vous en cercle. Choisis le nombre de joueurs, puis ferme le Duo : la mèche s'allume."))
                    : HowToStep(symbol: "person.3.fill", text: L("Mettez-vous en cercle. Choisis le nombre de joueurs, puis touche « Allumer la mèche ».")),
                HowToStep(symbol: "text.bubble.fill", text: L("L'écran donne le défi : un animal, un mot qui commence par B… Dis un mot qui va, touche l'écran et passe le téléphone à ton voisin.")),
                HowToStep(symbol: "flame.fill", text: L("La mèche est cachée : personne ne sait quand ça va exploser. Et le tic-tac accélère…")),
                duo ? HowToStep(symbol: "hand.point.up.left.fill", text: L("BOUM ! Ouvre le Duo et touche le joueur qui tenait la bombe. Trois bombes et il a perdu."))
                    : HowToStep(symbol: "hand.point.up.left.fill", text: L("BOUM ! Touche le joueur qui tenait la bombe. Trois bombes et il a perdu."))
            ]
        case .dessine:
            return [
                duo ? HowToStep(symbol: "book.fill", text: L("Le dessinateur tient le Duo ouvert comme un livre, l'écran extérieur tourné vers les autres."))
                    : HowToStep(symbol: "book.fill", text: L("Le dessinateur garde le mot secret pour lui, puis montre son dessin aux autres.")),
                HowToStep(symbol: "eye.slash.fill", text: L("Lui seul voit le mot secret. Il dessine avec le doigt, sans lettres ni chiffres !")),
                duo ? HowToStep(symbol: "person.3.fill", text: L("En face, les autres voient le dessin apparaître en direct sur l'écran extérieur, et crient leurs idées."))
                    : HowToStep(symbol: "person.3.fill", text: L("Les autres regardent le dessin et crient leurs idées.")),
                HowToStep(symbol: "camera.fill", text: L("Trouvé ? Touche « Trouvé ! » : la caméra prend les devineurs en photo. Un maximum de mots avant la fin du chrono !"))
            ]
        case .pliou:
            return [
                duo ? HowToStep(symbol: "sparkles", text: L("Un œuf de papier ! Ferme ton Duo pour le garder au chaud : il éclot au bout d'une minute."))
                    : HowToStep(symbol: "sparkles", text: L("Un œuf de papier ! Touche « Couver » pour le garder au chaud : il éclot au bout d'une minute.")),
                HowToStep(symbol: "fork.knife", text: L("Nourris Pliou, joue avec lui en le touchant, et lave-le en le frottant quand il en a besoin.")),
                duo ? HowToStep(symbol: "moon.zzz.fill", text: L("Fatigué ? Ferme le Duo : c'est la nuit, il dort sur l'écran extérieur."))
                    : HowToStep(symbol: "moon.zzz.fill", text: L("Fatigué ? Touche « Dodo » pour qu'il dorme.")),
                HowToStep(symbol: "flame.fill", text: L("Reviens chaque jour : il grandit, et ta série débloque des chapeaux."))
            ]
        case .morpion:
            return [
                HowToStep(symbol: "number", text: L("But : aligner trois symboles, en ligne, en colonne ou en diagonale.")),
                duo ? HowToStep(symbol: "rectangle.split.2x1.fill", text: L("Déplie le Duo à plat entre vous deux : chacun lit son tour à l'endroit."))
                    : HowToStep(symbol: "iphone", text: L("Pose le téléphone à plat entre vous deux, ou joue contre l'ordinateur.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Touche une case pour y poser ton symbole. L'ordinateur Imbattable ne perd jamais !")),
                HowToStep(symbol: "square.grid.3x3.fill", text: L("Super morpion : la case où tu joues envoie l'autre dans la petite grille du même endroit. Gagne trois grilles alignées."))
            ]
        case .puissance:
            return [
                HowToStep(symbol: "circle.grid.3x3.fill", text: L("But : aligner 4 jetons de ta couleur, en ligne, en colonne ou en diagonale.")),
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Plie le Duo en L : la grille debout, le lanceur sur la moitié posée à plat."))
                    : HowToStep(symbol: "iphone", text: L("La grille en haut, le lanceur en bas.")),
                HowToStep(symbol: "hand.draw.fill", text: L("Glisse le doigt sur le lanceur pour viser une colonne, lâche pour faire tomber le jeton. Tu peux aussi toucher la grille.")),
                HowToStep(symbol: "person.2.fill", text: L("Contre l'ordinateur (3 niveaux) ou à deux, chacun son tour."))
            ]
        case .bonneteau:
            return [
                duo ? HowToStep(symbol: "book.fill", text: L("À deux : ouvre le Duo comme un livre entre vous. Celui qui cache a l'écran intérieur, celui qui devine regarde l'écran extérieur."))
                    : HowToStep(symbol: "person.2.fill", text: L("À deux : celui qui cache mélange, l'autre regarde le même écran.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Touche un gobelet pour y cacher la boule, puis touche deux gobelets pour les échanger, aussi vite que tu veux.")),
                HowToStep(symbol: "number", text: L("Celui qui devine dit le numéro du gobelet. Puis on retourne le Duo et on inverse les rôles. Premier à 5 points !")),
                HowToStep(symbol: "person.fill", text: L("Seul : l'ordinateur mélange de plus en plus vite. Jusqu'à quel niveau iras-tu ?"))
            ]
        case .briques:
            return [
                HowToStep(symbol: "square.grid.3x2.fill", text: L("But : casser toutes les briques sans laisser tomber la balle.")),
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Plie le Duo en L : le mur debout, la raquette sur la moitié posée à plat. La balle traverse la charnière."))
                    : HowToStep(symbol: "iphone", text: L("Le mur en haut, la raquette en bas.")),
                HowToStep(symbol: "hand.draw.fill", text: L("Glisse le doigt pour bouger la raquette, touche pour lancer la balle. Le bord de la raquette envoie la balle en biais.")),
                HowToStep(symbol: "star.fill", text: L("Les briques ★ lâchent des capsules : raquette géante, trois balles, ralenti ou vie en plus. Les briques blanches résistent à deux coups, l'acier ne casse jamais."))
            ]
        case .rayon:
            return [
                HowToStep(symbol: "target", text: L("But : envoyer le laser sur la cible ronde.")),
                duo ? HowToStep(symbol: "book.fill", text: L("Ouvre ton Duo comme un livre. Plie ou déplie doucement : le miroir bleu tourne avec la charnière."))
                    : HowToStep(symbol: "hand.draw.fill", text: L("Glisse ton doigt sur le plateau : le miroir bleu tourne.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Les miroirs ronds tournent de 45° quand tu les touches.")),
                HowToStep(symbol: "checkmark.circle.fill", text: L("Garde le laser sur la cible un instant : niveau réussi !"))
            ]
        case .bascule:
            return [
                HowToStep(symbol: "basket.fill", text: L("But : faire tomber la bille dans le panier en ramassant les étoiles.")),
                duo ? HowToStep(symbol: "book.fill", text: L("Plie ou déplie ton Duo : plus tu le fermes, plus le tremplin se relève."))
                    : HowToStep(symbol: "hand.draw.fill", text: L("Glisse ton doigt vers le haut ou le bas pour régler le tremplin.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Touche « Lâcher la bille » pour la lancer.")),
                HowToStep(symbol: "star.fill", text: L("Ramasse les 3 étoiles en route pour un sans-faute."))
            ]
        case .filet:
            return [
                HowToStep(symbol: "figure.table.tennis", text: L("But : marquer 7 points avant l'ordinateur.")),
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Plie ton Duo en L et pose-le sur la table : la charnière devient le filet."))
                    : HowToStep(symbol: "iphone", text: L("Tiens ton téléphone droit : la ligne du milieu est le filet.")),
                HowToStep(symbol: "hand.point.up.left.fill", text: L("Ta raquette suit ton doigt sur la moitié du bas. Touche l'écran pour servir.")),
                HowToStep(symbol: "arrow.up.forward", text: L("Pousse vers le filet pour frapper fort, de côté pour viser un coin. L'ordinateur renvoie tout seul."))
            ]
        case .airHockey:
            return [
                HowToStep(symbol: "rotate.right.fill", text: L("Tourne le téléphone à l'horizontale et pose-le ouvert à plat.")),
                HowToStep(symbol: "hand.draw.fill", text: L("Glisse ton maillet sur ta moitié pour frapper le palet. La charnière est la ligne du milieu.")),
                HowToStep(symbol: "person.2.fill", text: L("Seul contre l'ordinateur, ou à deux : un joueur à chaque bout.")),
                HowToStep(symbol: "flag.checkered", text: L("Le premier à 7 buts gagne."))
            ]
        case .billard:
            return [
                HowToStep(symbol: "rotate.right.fill", text: L("Tourne le téléphone à l'horizontale et pose-le ouvert à plat : la table prend tout l'écran.")),
                HowToStep(symbol: "hand.draw.fill", text: L("Pose le doigt sur la table et tire vers l'arrière, comme une queue de billard. Plus tu tires, plus tu tapes fort.")),
                HowToStep(symbol: "hand.raised.fill", text: L("Lâche pour tirer. La ligne pointillée montre où part la bille blanche.")),
                HowToStep(symbol: "circle.grid.cross.fill", text: L("Rentre toutes tes billes (pleines ou rayées), puis la noire. À deux, on joue chacun son tour."))
            ]
        case .chess:
            return [
                duo ? HowToStep(symbol: "rectangle.split.2x1.fill", text: L("Déplie ton Duo à plat entre vous deux : chacun voit ses pièces à l'endroit."))
                    : HowToStep(symbol: "iphone", text: L("Pose le téléphone à plat entre vous deux, ou joue contre l'ordinateur.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Touche une pièce pour voir ses coups, puis touche la case d'arrivée.")),
                HowToStep(symbol: "timer", text: L("Avec la pendule, replie un peu le Duo pour la mettre en pause.")),
                HowToStep(symbol: "crown.fill", text: L("Toutes les règles sont là : roque, prise en passant, promotion, pat et nulles."))
            ]
        case .draughts:
            return [
                duo ? HowToStep(symbol: "rectangle.split.2x1.fill", text: L("Déplie ton Duo à plat entre vous deux : chacun voit ses pions à l'endroit."))
                    : HowToStep(symbol: "iphone", text: L("Pose le téléphone à plat entre vous deux, ou joue contre l'ordinateur.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Touche un pion, puis sa case d'arrivée.")),
                HowToStep(symbol: "exclamationmark.circle.fill", text: L("Prendre est obligatoire, et il faut prendre le plus de pièces possible.")),
                HowToStep(symbol: "crown.fill", text: L("Un pion qui arrive au bout devient une dame : elle vole sur toute la diagonale."))
            ]
        case .luciole:
            return [
                HowToStep(symbol: "sparkles", text: L("But : guider la luciole jusqu'au bout du voyage en ramassant la lumière.")),
                HowToStep(symbol: "hand.point.up.left.fill", text: L("Dans la prairie, Duo ouvert : la luciole suit ton doigt. Ramasse les lucioles amies.")),
                duo ? HowToStep(symbol: "rectangle.portrait.on.rectangle.portrait", text: L("Devant la grotte, ferme ton Duo : le voyage continue sur l'écran extérieur. Touche à gauche ou à droite pour éviter les rochers."))
                    : HowToStep(symbol: "rectangle.portrait.on.rectangle.portrait", text: L("Devant la grotte, touche « Entrer » : touche à gauche ou à droite pour éviter les rochers.")),
                duo ? HowToStep(symbol: "book.fill", text: L("À la sortie de la grotte, rouvre ton Duo pour retrouver la prairie."))
                    : HowToStep(symbol: "book.fill", text: L("À la sortie de la grotte, touche « Sortir » pour retrouver la prairie."))
            ]
        case .ecole:
            return [
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Plie le Duo en L et pose-le sur la table : en haut le tableau, en bas l'ardoise."))
                    : HowToStep(symbol: "iphone", text: L("La question s'affiche en haut, les réponses en bas.")),
                HowToStep(symbol: "speaker.wave.2.fill", text: L("La maîtresse lit la question à voix haute. Touche le haut-parleur pour l'entendre encore.")),
                HowToStep(symbol: "hand.draw.fill", text: L("Réponds en touchant un bouton, ou écris le nombre à la craie avec ton doigt sur l'ardoise, puis touche « Valider ».")),
                HowToStep(symbol: "star.fill", text: L("Chaque bonne réponse colle une étoile au tableau. 10 questions par leçon."))
            ]
        case .piano:
            return [
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Plie le Duo en L comme un pupitre : le clavier à plat, la partition debout."))
                    : HowToStep(symbol: "iphone", text: L("La partition en haut, le clavier en bas.")),
                HowToStep(symbol: "music.note.list", text: L("Choisis un morceau. En mode « Apprendre », la touche à jouer clignote.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Joue avec plusieurs doigts à la fois. Les flèches changent d'octave.")),
                HowToStep(symbol: "ear.fill", text: L("« Écouter » joue le morceau pour toi, « Libre » te laisse improviser."))
            ]
        case .soleil:
            return [
                duo ? HowToStep(symbol: "rectangle.portrait.on.rectangle.portrait", text: L("Ferme le Duo et pose-le debout au bout de la pièce : l'écran extérieur et sa caméra face aux joueurs."))
                    : HowToStep(symbol: "iphone", text: L("Pose le téléphone debout au bout de la pièce, la caméra face aux joueurs.")),
                HowToStep(symbol: "speaker.wave.3.fill", text: L("Pas besoin de voir l'écran : l'arbitre parle. On avance pendant « Un, deux, trois… », on se fige à « soleil ! ».")),
                HowToStep(symbol: "camera.fill", text: L("Qui bouge est pris en photo, et la voix annonce qui retourne au départ : le joueur de gauche, du milieu ou de droite.")),
                HowToStep(symbol: "hand.raised.fill", text: L("Le premier arrivé pose la main sur la caméra : gagné !"))
            ]
        case .ferme:
            return [
                HowToStep(symbol: "leaf.fill", text: L("Choisis une plante et une durée, puis touche « Planter ».")),
                duo ? HowToStep(symbol: "rectangle.portrait.on.rectangle.portrait", text: L("Ferme ton Duo : la plante pousse sur l'écran extérieur pendant que tu te concentres."))
                    : HowToStep(symbol: "iphone", text: L("Pose ton téléphone et ne quitte pas Origamo.")),
                HowToStep(symbol: "exclamationmark.triangle.fill", text: L("Rouvert trop tôt ? Tu as 10 secondes pour refermer, sinon la plante fane.")),
                HowToStep(symbol: "tree.fill", text: BuildFlags.realTrees ? L("Fais fleurir les 8 plantes : on plante un vrai arbre pour toi.")
                                                                          : L("Fais fleurir les 8 plantes pour compléter ton jardin."))
            ]
        case .bataille:
            return [
                HowToStep(symbol: "scope", text: L("But : couler les 5 bateaux de l'autre avant qu'il coule les tiens.")),
                HowToStep(symbol: "shuffle", text: L("Chacun place sa flotte en secret : touche Mélanger jusqu'à ce qu'elle te plaise.")),
                HowToStep(symbol: "hand.tap.fill", text: L("En haut, la mer d'en face : touche une case pour tirer. En bas, ta flotte et les tirs reçus.")),
                duo ? HowToStep(symbol: "iphone.gen3", text: L("À deux : après ton tir, ferme le Duo et passe-le. L'autre le rouvre pour jouer : le pli cache les grilles."))
                    : HowToStep(symbol: "hand.raised.fill", text: L("À deux : après ton tir, passe le téléphone sans regarder."))
            ]
        case .carres:
            return [
                HowToStep(symbol: "square.grid.3x3.square", text: L("But : prendre le plus de carrés.")),
                HowToStep(symbol: "hand.tap.fill", text: L("À ton tour, touche entre deux points pour tracer un trait.")),
                HowToStep(symbol: "square.fill", text: L("Tu fermes un carré ? Il prend ta couleur et ton initiale, et tu rejoues.")),
                HowToStep(symbol: "person.2.fill", text: L("Duo ouvert à plat entre vous deux. Touche ton initiale avant de commencer pour la changer."))
            ]
        case .mines:
            return [
                HowToStep(symbol: "flag.checkered", text: L("But : ouvrir toutes les cases sans mine.")),
                HowToStep(symbol: "number", text: L("Un chiffre dit combien de mines touchent la case.")),
                duo ? HowToStep(symbol: "iphone.gen3", text: L("Duo à plat : tu creuses. Plie-le un peu : tu poses des drapeaux."))
                    : HowToStep(symbol: "flag.fill", text: L("Appui long ou bouton Drapeau pour marquer une mine.")),
                HowToStep(symbol: "hand.point.up.left.fill", text: L("Le premier toucher n'est jamais une mine."))
            ]
        case .peche:
            return [
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Plie le Duo en L : en haut le ciel et ta barque, en bas le fond de l'eau. La charnière, c'est la surface."))
                    : HowToStep(symbol: "iphone", text: L("En haut le ciel et ta barque, en bas le fond de l'eau.")),
                duo ? HowToStep(symbol: "arrow.up.and.down", text: L("Pour lancer, referme et rouvre le Duo d'un coup (ou touche LANCER). Plus tu laisses couler, plus c'est profond et rare."))
                    : HowToStep(symbol: "hand.tap.fill", text: L("Touche LANCER, puis STOP au bon moment. Plus tu laisses couler, plus c'est profond et rare.")),
                HowToStep(symbol: "exclamationmark", text: L("Ça mord ? Touche FERRER tout de suite, ou donne un petit coup de charnière.")),
                duo ? HowToStep(symbol: "dial.medium.fill", text: L("Mouline en pliant et dépliant doucement, ou garde MOULINER appuyé. Trop vite, ou trop fort quand le poisson tire : la ligne casse."))
                    : HowToStep(symbol: "dial.medium.fill", text: L("Garde MOULINER appuyé, et relâche quand la ligne devient rouge, sinon elle casse.")),
                HowToStep(symbol: "book.closed.fill", text: L("Chaque prise rapporte des pièces pour améliorer canne, moulinet et appât. Complète ton carnet : 15 prises à trouver."))
            ]
        case .golf:
            return [
                HowToStep(symbol: "figure.golf", text: L("But : mettre la balle dans le trou en un minimum de coups, sur 9 trous.")),
                HowToStep(symbol: "hand.draw.fill", text: L("Tire le doigt en arrière, comme un lance-pierre, puis lâche. Plus tu tires loin, plus c'est fort.")),
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Plie le Duo : la moitié du haut se relève et penche. La balle y roule vers la charnière. Sers-t'en pour la ramener !"))
                    : HowToStep(symbol: "iphone", text: L("Le parcours passe du haut au bas de l'écran.")),
                HowToStep(symbol: "drop.fill", text: L("Le sable freine, l'eau coûte un coup. À deux, chacun joue le trou à son tour."))
            ]
        case .comete:
            return [
                HowToStep(symbol: "hand.draw.fill", text: L("Glisse le doigt n'importe où pour piloter ton vaisseau. Il tire tout seul.")),
                duo ? HowToStep(symbol: "iphone.gen3", text: L("Plie le Duo à moitié puis rouvre-le : une bombe efface tous les tirs et frappe tous les ennemis."))
                    : HowToStep(symbol: "burst.fill", text: L("Touche BOMBE pour effacer tous les tirs et frapper tous les ennemis.")),
                HowToStep(symbol: "star.fill", text: L("Attrape les bonus : tir plus puissant, bouclier, bombe en plus.")),
                HowToStep(symbol: "exclamationmark.triangle.fill", text: L("Toutes les 5 vagues, un vaisseau mère. Tu as 3 vies."))
            ]
        case .sisyphe:
            return [
                HowToStep(symbol: "rotate.right.fill", text: L("Tiens le téléphone à l'horizontale. Le bonhomme pousse son rocher d'un bord à l'autre, tout seul.")),
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Tu es la colline : relève la moitié droite du Duo. Si la pente est assez forte, le rocher repart en arrière et le renverse."))
                    : HowToStep(symbol: "hand.draw.fill", text: L("Tu es la colline : glisse le doigt vers le haut pour relever la moitié droite. Si la pente est assez forte, le rocher repart en arrière et le renverse.")),
                HowToStep(symbol: "arrow.uturn.backward", text: L("Remets à plat : il se relève et recommence, un peu plus fort et plus rapide à chaque chute.")),
                HowToStep(symbol: "flag.fill", text: L("S'il arrive au bout, il a gagné, et tout repart du début."))
            ]
        case .cascade:
            return [
                HowToStep(symbol: "dollarsign.circle.fill", text: L("But : faire tomber le plus de pièces possible du bord du plateau, et améliorer ta machine.")),
                duo ? HowToStep(symbol: "laptopcomputer", text: L("Plie le Duo en L : les pièces tombent sur la moitié debout, rebondissent sur les clous et atterrissent sur le plateau posé à plat."))
                    : HowToStep(symbol: "iphone", text: L("Les pièces tombent en haut et atterrissent sur le plateau en bas.")),
                HowToStep(symbol: "hand.tap.fill", text: L("Touche LÂCHER (ou le plateau) pour lâcher une pièce. Le poussoir les fait glisser : celles qui tombent devant rapportent, celles qui tombent sur les côtés sont perdues.")),
                HowToStep(symbol: "sparkles", text: L("Vise la cible rose : une pièce qui la traverse en lâche 4. Les pièces d'or valent 10, et un diamant lance la CASCADE : tout vaut double.")),
                duo ? HowToStep(symbol: "arrow.up.and.down.and.sparkles", text: L("Plie et déplie le Duo d'un coup pour secouer le plateau."))
                    : HowToStep(symbol: "arrow.up.and.down.and.sparkles", text: L("Touche « Secouer » pour bousculer le plateau."))
            ]
        }
    }
}

// MARK: - Dessin de la position du Duo

/// Petit dessin du Duo vu de côté, dans la position du jeu.
struct PostureIcon: View {
    let posture: Posture
    var color: Color = .white
    var lineWidth: CGFloat = 3

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let stroke = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            let shade = GraphicsContext.Shading.color(color)
            var p = Path()
            switch posture {
            case .flat:
                p.move(to: CGPoint(x: w * 0.08, y: h * 0.7))
                p.addLine(to: CGPoint(x: w * 0.92, y: h * 0.7))
                context.stroke(p, with: shade, style: stroke)
                context.fill(Path(ellipseIn: CGRect(x: w * 0.47, y: h * 0.62, width: w * 0.06, height: w * 0.06)), with: shade)
            case .lShape, .standing:
                p.move(to: CGPoint(x: w * 0.2, y: h * 0.15))
                p.addLine(to: CGPoint(x: w * 0.2, y: h * 0.78))
                p.addLine(to: CGPoint(x: w * 0.85, y: h * 0.78))
                context.stroke(p, with: shade, style: stroke)
                if posture == .standing {
                    // Les joueurs, en face
                    for k in 0..<2 {
                        let x = w * (0.62 + 0.18 * CGFloat(k))
                        context.fill(Path(ellipseIn: CGRect(x: x - w * 0.05, y: h * 0.18, width: w * 0.1, height: w * 0.1)), with: shade)
                        var body = Path()
                        body.move(to: CGPoint(x: x, y: h * 0.3))
                        body.addLine(to: CGPoint(x: x, y: h * 0.55))
                        context.stroke(body, with: shade, style: stroke)
                    }
                }
            case .fold:
                p.move(to: CGPoint(x: w * 0.12, y: h * 0.3))
                p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.8))
                p.addLine(to: CGPoint(x: w * 0.88, y: h * 0.3))
                context.stroke(p, with: shade, style: stroke)
                var arc = Path()
                arc.addArc(center: CGPoint(x: w * 0.5, y: h * 0.8), radius: w * 0.3,
                           startAngle: .degrees(-150), endAngle: .degrees(-30), clockwise: false)
                context.stroke(arc, with: .color(color.opacity(0.6)), style: StrokeStyle(lineWidth: lineWidth * 0.6, lineCap: .round, dash: [2, 4]))
            case .closed:
                for k in 0..<2 {
                    var s = Path()
                    let y = h * (0.52 + 0.14 * CGFloat(k))
                    s.move(to: CGPoint(x: w * 0.15, y: y))
                    s.addLine(to: CGPoint(x: w * 0.85, y: y))
                    context.stroke(s, with: shade, style: stroke)
                }
                var hinge = Path()
                hinge.addArc(center: CGPoint(x: w * 0.15, y: h * 0.59), radius: h * 0.07, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: false)
                context.stroke(hinge, with: shade, style: stroke)
            case .forehead:
                // Une tête et le téléphone fermé posé sur le front
                context.stroke(Path(ellipseIn: CGRect(x: w * 0.12, y: h * 0.2, width: w * 0.42, height: h * 0.62)), with: shade, style: stroke)
                var phone = Path()
                phone.addRoundedRect(in: CGRect(x: w * 0.56, y: h * 0.18, width: w * 0.12, height: h * 0.44), cornerSize: CGSize(width: 3, height: 3))
                context.stroke(phone, with: shade, style: stroke)
                var rays = Path()
                for k in 0..<3 {
                    let y = h * (0.28 + 0.12 * CGFloat(k))
                    rays.move(to: CGPoint(x: w * 0.74, y: y))
                    rays.addLine(to: CGPoint(x: w * 0.9, y: y - h * 0.04 + h * 0.04 * CGFloat(k)))
                }
                context.stroke(rays, with: .color(color.opacity(0.7)), style: StrokeStyle(lineWidth: lineWidth * 0.6, lineCap: .round))
            case .closedOpen:
                // Fermé à gauche, une flèche, puis ouvert à plat à droite
                var q = Path()
                q.move(to: CGPoint(x: w * 0.08, y: h * 0.66))
                q.addLine(to: CGPoint(x: w * 0.4, y: h * 0.66))
                q.move(to: CGPoint(x: w * 0.08, y: h * 0.78))
                q.addLine(to: CGPoint(x: w * 0.4, y: h * 0.78))
                context.stroke(q, with: shade, style: stroke)
                p.move(to: CGPoint(x: w * 0.58, y: h * 0.72))
                p.addLine(to: CGPoint(x: w * 0.92, y: h * 0.72))
                context.stroke(p, with: shade, style: stroke)
                var arrow = Path()
                arrow.move(to: CGPoint(x: w * 0.38, y: h * 0.38))
                arrow.addQuadCurve(to: CGPoint(x: w * 0.58, y: h * 0.38), control: CGPoint(x: w * 0.48, y: h * 0.18))
                arrow.move(to: CGPoint(x: w * 0.52, y: h * 0.3))
                arrow.addLine(to: CGPoint(x: w * 0.58, y: h * 0.38))
                arrow.addLine(to: CGPoint(x: w * 0.5, y: h * 0.42))
                context.stroke(arrow, with: .color(color.opacity(0.8)), style: StrokeStyle(lineWidth: lineWidth * 0.7, lineCap: .round, lineJoin: .round))
            case .book:
                // Un livre ouvert, tenu face à un joueur
                p.move(to: CGPoint(x: w * 0.1, y: h * 0.3))
                p.addLine(to: CGPoint(x: w * 0.3, y: h * 0.78))
                p.addLine(to: CGPoint(x: w * 0.5, y: h * 0.3))
                context.stroke(p, with: shade, style: stroke)
                let x = w * 0.78
                context.fill(Path(ellipseIn: CGRect(x: x - w * 0.06, y: h * 0.18, width: w * 0.12, height: w * 0.12)), with: shade)
                var body = Path()
                body.move(to: CGPoint(x: x, y: h * 0.34))
                body.addLine(to: CGPoint(x: x, y: h * 0.7))
                context.stroke(body, with: shade, style: stroke)
            case .openClose:
                p.move(to: CGPoint(x: w * 0.08, y: h * 0.72))
                p.addLine(to: CGPoint(x: w * 0.42, y: h * 0.72))
                context.stroke(p, with: shade, style: stroke)
                var q = Path()
                q.move(to: CGPoint(x: w * 0.6, y: h * 0.66))
                q.addLine(to: CGPoint(x: w * 0.92, y: h * 0.66))
                q.move(to: CGPoint(x: w * 0.6, y: h * 0.78))
                q.addLine(to: CGPoint(x: w * 0.92, y: h * 0.78))
                context.stroke(q, with: shade, style: stroke)
                var arrow = Path()
                arrow.move(to: CGPoint(x: w * 0.42, y: h * 0.38))
                arrow.addQuadCurve(to: CGPoint(x: w * 0.62, y: h * 0.38), control: CGPoint(x: w * 0.52, y: h * 0.18))
                arrow.move(to: CGPoint(x: w * 0.56, y: h * 0.3))
                arrow.addLine(to: CGPoint(x: w * 0.62, y: h * 0.38))
                arrow.addLine(to: CGPoint(x: w * 0.54, y: h * 0.42))
                context.stroke(arrow, with: .color(color.opacity(0.8)), style: StrokeStyle(lineWidth: lineWidth * 0.7, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityLabel(posture.label)
    }
}

// MARK: - Mode d'emploi

struct HowToSheet: View {
    let game: GameID
    @Environment(\.dismiss) private var dismiss
    @State private var hingePresent = DuoSupport.apisAvailable

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Spacer()
                    IconButton(symbol: "xmark", label: L("Fermer")) { dismiss() }
                }
                HStack(spacing: 16) {
                    ZStack {
                        PaperSheet(color: game.paper, cornerRadius: 22, ear: 20, lift: 0.9)
                        PostureIcon(posture: game.posture, color: Paper.ink, lineWidth: 3.5)
                            .padding(16)
                    }
                    .frame(width: 96, height: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L("Comment jouer"))
                            .font(.system(.subheadline, design: .rounded, weight: .heavy))
                            .foregroundStyle(Paper.accent)
                        Text(game.title)
                            .font(.paperTitle(32))
                            .minimumScaleFactor(0.6)
                            .lineLimit(2)
                        Text("\(game.posture.label) · \(game.players)")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(Paper.inkSoft)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(game.howTo(duo: hingePresent).enumerated()), id: \.element.id) { item in
                        HStack(alignment: .top, spacing: 14) {
                            ZStack {
                                Circle().fill(game.paper)
                                Circle().stroke(Paper.shadow.opacity(0.12), lineWidth: 0.75)
                                Text("\(item.offset + 1)")
                                    .font(.paperTitle(17))
                                    .foregroundStyle(Paper.ink)
                            }
                            .frame(width: 34, height: 34)
                            .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 6) {
                                Image(systemName: item.element.symbol)
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundStyle(Paper.ink.opacity(0.7))
                                    .accessibilityHidden(true)
                                Text(item.element.text)
                                    .font(.system(.body, design: .rounded, weight: .medium))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .background(PaperSheet(color: Paper.sheet, cornerRadius: 18, lift: 0.6))
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel(L("Étape \(item.offset + 1) : \(item.element.text)"))
                    }
                }

                Button {
                    dismiss()
                } label: {
                    Label(L("C'est parti !"), systemImage: "play.fill")
                }
                .buttonStyle(ChunkyButtonStyle(color: game.paper, textColor: Paper.ink, height: 60))
            }
            .padding(22)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .paperScreen()
        .onHingeAngle { if $0 != nil { hingePresent = true } }
    }
}

/// Bouton « ? » qui ouvre le mode d'emploi du jeu.
struct HowToButton: View {
    let game: GameID
    @State private var open = false

    var body: some View {
        IconButton(symbol: "questionmark", label: L("Comment jouer")) { open = true }
            .sheet(isPresented: $open) { HowToSheet(game: game) }
    }
}

/// Feuille de papier pliée en deux : la moitié haute un peu plus claire, avec un pli en diagonale.
struct FoldedPaper: View {
    let color: Color
    var cornerRadius: CGFloat = 26

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(color)
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(LinearGradient(stops: [
                    .init(color: .white.opacity(0.32), location: 0),
                    .init(color: .white.opacity(0.10), location: 0.499),
                    .init(color: .black.opacity(0.10), location: 0.501),
                    .init(color: .black.opacity(0.22), location: 1)
                ], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
    }
}
