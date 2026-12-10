import Foundation

// MARK: - Les équipes

/// Une équipe d'en face : à chaque but marqué, la suivante entre en jeu, un peu plus forte.
struct Team {
    let fr: String
    let en: String
    /// Les couleurs du maillot et du short.
    let kit: UInt32
    let shorts: UInt32

    var name: String { Lang.text(fr, en) }

    static let all: [Team] = [
        Team(fr: "FC Dimanche Matin", en: "Sunday Morning FC", kit: 0xF2C230, shorts: 0x2B3A55),
        Team(fr: "Les Vétérans du Canal", en: "Canal Veterans", kit: 0x3FA7D6, shorts: 0xF4F4F4),
        Team(fr: "AS Rond-Point", en: "Roundabout United", kit: 0xF08A24, shorts: 0x20242C),
        Team(fr: "Olympique du Parking", en: "Car Park Olympic", kit: 0x8E5BD0, shorts: 0xF4F4F4),
        Team(fr: "Racing des Pelouses", en: "Lawn Racing Club", kit: 0x2FB67C, shorts: 0x13402B),
        Team(fr: "Étoile du Kiosque", en: "Kiosk Star", kit: 0xE5E7EB, shorts: 0xD13B4F),
        Team(fr: "Sporting Bitume", en: "Sporting Asphalt", kit: 0x30343C, shorts: 0xF2C230),
        Team(fr: "Union des Clochers", en: "Steeple Union", kit: 0xD8527A, shorts: 0x2A1830),
        Team(fr: "Dynamo Périphérique", en: "Ring Road Dynamo", kit: 0x1F6FEB, shorts: 0x0B1F44),
        Team(fr: "Athlétic Grande Roue", en: "Big Wheel Athletic", kit: 0x12B5B0, shorts: 0x083B3A),
        Team(fr: "Real Belvédère", en: "Real Belvedere", kit: 0xF4F4F4, shorts: 0xC9A227),
        Team(fr: "Les Invaincus", en: "The Unbeaten", kit: 0x111318, shorts: 0xE0B43A),
    ]

    /// L'équipe du k-ième engagement (après la dernière, on recommence au début, toujours plus fort).
    static func at(_ k: Int) -> Team { all[k % all.count] }
}

/// Le sport qu'on joue. Le terrain a la même taille et le ballon se dirige pareil ; ce qui change, c'est la cible
/// (un but, un panier), la façon d'y marquer et le décor.
enum Sport: String, CaseIterable, Identifiable {
    /// (Le match : du football à deux équipes, avec un chrono et un but à défendre.)
    case foot, basket, match

    var id: String { rawValue }

    /// Les sports proposés aux joueurs (tant qu'il n'y en a qu'un, l'accueil ne montre pas de choix).
    static let offered: [Sport] = [.foot, .basket, .match]

    var name: String {
        switch self {
        case .foot: return T("Football", "Soccer")
        case .basket: return T("Basket", "Basketball")
        case .match: return T("Match", "Match")
        }
    }

    /// Le pictogramme du sport (SF Symbols).
    var symbol: String {
        switch self {
        case .foot: return "soccerball"
        case .basket: return "basketball.fill"
        case .match: return "sportscourt.fill"
        }
    }

    /// Deux équipes, un chrono : on a des coéquipiers, et un but à défendre.
    var versus: Bool { self == .match }

}

/// Un geste réussi : chacun rapporte des points.
enum Trick: String, CaseIterable {
    case goal, corner, rocket, volley, flash, post, fire, curl, three, dunk, dodge, leap, feint, save, pass

    var points: Int {
        switch self {
        case .goal: return 1000
        case .corner: return 600
        case .rocket: return 400
        case .volley: return 500
        case .flash: return 500
        case .post: return 700
        case .fire: return 800
        case .curl: return 600
        case .three: return 600
        case .dunk: return 700
        case .dodge: return 150
        case .leap: return 250
        case .feint: return 100
        case .save: return 200
        case .pass: return 150
        }
    }

    var name: String {
        switch self {
        case .goal: return T("But", "Goal")
        case .corner: return T("En pleine lucarne", "Top corner")
        case .rocket: return T("Boulet de canon", "Thunderbolt")
        case .volley: return T("Reprise de volée", "Volley")
        case .flash: return T("But éclair", "Lightning goal")
        case .post: return T("Poteau rentrant", "In off the post")
        case .fire: return T("Frappe de feu", "Fire shot")
        case .curl: return T("Frappe enroulée", "Curler")
        case .three: return T("Panier à trois points", "Three-pointer")
        case .dunk: return T("Dunk", "Dunk")
        case .dodge: return T("Tacle esquivé", "Tackle dodged")
        case .leap: return T("Saute-mouton", "Leapfrog")
        case .feint: return T("Crochet", "Side-step")
        case .save: return T("Sauvé sur la ligne", "Saved on the line")
        case .pass: return T("Passe", "Pass")
        }
    }

    /// Le nom du geste dans un sport donné (au basket, un but est un panier, le poteau est la planche...).
    func name(in sport: Sport) -> String {
        guard sport == .basket else { return name }
        switch self {
        case .goal: return T("Panier", "Basket")
        case .volley: return T("Alley-oop", "Alley-oop")
        case .flash: return T("Panier éclair", "Lightning basket")
        case .post: return T("Avec la planche", "Off the glass")
        case .fire: return T("Panier de feu", "Fire basket")
        case .dodge: return T("Défenseur esquivé", "Defender dodged")
        default: return name
        }
    }

    /// Le nom du geste dans le sport joué.
    func title(in sport: Sport) -> String { sport == .basket ? name(in: sport) : name }
}

// MARK: - Les défis

/// Le défi d'un niveau. Les deux premiers niveaux n'en ont pas : on apprend. Ensuite chaque niveau a le sien, et à
/// partir du dixième, deux à la fois.
enum Twist: Int, CaseIterable {
    /// Cinq joueurs en ligne en travers de la route ; le vent de travers ; la pluie (tout glisse) ; un colosse au
    /// milieu du terrain ; le brouillard ; la gravité de la Lune ; les bourrasques (un vent qui tourne).
    case wall, wind, rain, giant, fog, moon, gale

    var bit: Int { 1 << rawValue }

    /// Son nom. Au basket on joue en salle : la pluie devient un parquet ciré, le vent un courant d'air.
    func name(in sport: Sport) -> String {
        let hoops = sport == .basket
        switch self {
        case .wall: return Lang.text("Le mur", "The wall")
        case .wind: return hoops ? Lang.text("Courant d'air", "Draught") : Lang.text("Vent de travers", "Crosswind")
        case .rain: return hoops ? Lang.text("Parquet ciré", "Waxed floor") : Lang.text("Sous la pluie", "In the rain")
        case .giant: return Lang.text("Le colosse", "The giant")
        case .fog: return hoops ? Lang.text("Fumigènes", "Smoke") : Lang.text("Brouillard", "Fog")
        case .moon: return Lang.text("Gravité lunaire", "Moon gravity")
        case .gale: return hoops ? Lang.text("Clim en folie", "Wild air-con") : Lang.text("Bourrasques", "Gusts")
        }
    }

    /// Ce qu'il change, en une phrase.
    var hint: String {
        switch self {
        case .wall: return Lang.text("Cinq joueurs en ligne te barrent la route.", "Five players in a line block your way.")
        case .wind: return Lang.text("Le ballon est poussé de côté, surtout en l'air.", "The ball is pushed sideways, most of all in the air.")
        case .rain: return Lang.text("Ça glisse : le ballon file et tourne mal.", "It's slippery: the ball runs on and turns badly.")
        case .giant: return Lang.text("Trop grand pour être sauté : contourne-le.", "Too tall to jump over: go around him.")
        case .fog: return Lang.text("On ne voit plus le fond du terrain.", "You can't see the far end any more.")
        case .moon: return Lang.text("Tout retombe lentement, toi compris.", "Everything comes down slowly, you included.")
        case .gale: return Lang.text("Le vent tourne sans prévenir.", "The wind turns without warning.")
        }
    }

    var symbol: String {
        switch self {
        case .wall: return "shield.lefthalf.filled"
        case .wind: return "wind"
        case .rain: return "cloud.rain.fill"
        case .giant: return "figure.stand"
        case .fog: return "cloud.fog.fill"
        case .moon: return "moon.stars.fill"
        case .gale: return "tornado"
        }
    }

    /// Les défis du niveau k + 1 (k buts déjà marqués).
    static func at(_ k: Int) -> [Twist] {
        guard k >= 2 else { return [] }
        let all = Twist.allCases
        let first = all[(k - 2) % all.count]
        return k < 9 ? [first] : [first, all[(k + 1) % all.count]]
    }

    /// Les mêmes, en un seul nombre (un bit par défi) : c'est ce que la partie regarde à chaque pas.
    static func mask(_ k: Int) -> Int {
        guard k >= 2 else { return 0 }
        let count = Twist.allCases.count
        let first = 1 << ((k - 2) % count)
        return k < 9 ? first : first | 1 << ((k + 1) % count)
    }
}

// MARK: - La partie

/// L'état d'un acteur (dix joueurs, puis le gardien).
struct ActorState {
    var x = 0.0
    var y = 0.0
    /// Délai avant de pouvoir retoucher le ballon.
    var cool = 0.0
    /// Joueur : 0 debout, 1 en plein tacle, 2 à terre. Gardien : 0 debout, 1 plongeon, 2 à terre, 3 ballon en main.
    var mode = 0
    var timer = 0.0
    /// La direction dans laquelle il regarde (pour le gardien : le côté de son plongeon).
    var fx = 0.0
    var fy = -1.0
    var vx = 0.0
    var vy = 0.0
    /// Pendant un tacle : la plus petite distance au ballon (-1 s'il l'a touché).
    var closest = 9.0
    /// Debout : le ballon est passé tout près. En tacle : le ballon lui est passé par-dessus.
    var brushed = false
    /// Son poste du moment : il suit le ballon avec un temps de retard qui lui est propre.
    var ax = 0.0
    var ay = 0.0
}

/// Toute la règle du jeu. On est le ballon : on marque autant de buts que possible, l'équipe d'en face se renforce
/// à chaque but, ses joueurs dégagent le ballon vers la touche, et la partie s'arrête quand le ballon sort du terrain.
/// Quand le ballon entre dans la surface, le jeu se fige : on arme sa frappe (une direction, une force) et on tire.
/// Plus la frappe est forte, plus elle part vite et haut ; trop forte, elle passe au-dessus de la barre.
///
/// Repère : x en travers du terrain (0 au milieu), y vers le but (0 derrière soi, `length` sur la ligne de but),
/// h la hauteur du ballon au-dessus de l'herbe.
///
/// C'est le même calcul que tools/sim.py, qui sert à doser la difficulté : ce qui change ici doit changer là-bas.
struct Match {
    static let dt = 1.0 / 60
    static let width = 40.0
    static let length = 72.0
    /// Demi-largeur du but.
    static let goal = 3.6
    static let ball = 0.45
    static let gravity = 20.0
    static let jump = 13.0
    /// Vitesse maximale en roulant.
    static let top = 20.0
    /// L'herbe freine doucement : doigt levé, le ballon roule longtemps et garde l'essentiel de sa vitesse une seconde.
    static let drag = 0.55
    static let brake = 1.2
    /// L'adhérence : un balayage de cette force (en m/s) efface tout ce que le ballon avait de travers ; un plus léger,
    /// seulement une part. Le ballon tourne avec le doigt au lieu de déraper.
    static let grip = 5.0
    /// Entre deux bruits de balayage (le ballon, lui, répond sans attendre).
    static let hush = 0.28
    /// Combien de temps un saut demandé en l'air reste en attente de la retombée.
    static let patience = 0.35
    /// La jauge de feu : le temps de jeu qu'il faut pour la remplir, ce qu'ajoute chaque geste réussi, la puissance
    /// qu'elle donne à une frappe quand elle n'est pas pleine, et celle d'une frappe de feu (jauge pleine).
    static let fill = 28.0
    static let spark = 0.04
    static let boost = 0.2
    static let inferno = 1.8
    /// L'effet le plus fort qu'on peut donner à une frappe en vol (accélération de côté, en m/s²).
    static let curve = 26.0
    /// L'élan d'un coup de doigt : même léger, il lance franchement le ballon ; plus vif, il le lance à fond.
    static let pushMin = 15.0
    static let pushMax = 20.0
    /// Part de l'élan qui reste quand le ballon est en l'air.
    static let air = 0.4
    /// Temps minimal entre deux coups de doigt.
    static let rest = 0.1
    /// Au-dessus de cette hauteur, le ballon passe par-dessus un joueur à terre.
    static let low = 0.5
    /// Force minimale d'un dégagement (il est plus fort quand la touche est loin).
    static let kick = 12.0
    static let turn = 38.0
    static let lunge = 19.0
    /// Un tacle qui passe à moins de ça sans toucher : esquive.
    static let near = 1.2
    static let body = 0.55
    /// Un joueur debout touche le ballon jusqu'à cette hauteur : au sommet d'un grand saut, on lui passe au-dessus.
    static let head = 2.4
    static let keeperBody = 0.62
    /// Au-dessus de cette hauteur, le ballon passe au-dessus de la barre.
    static let bar = 2.3
    /// Le panier (au basket) : la distance de l'anneau à la ligne de fond, sa hauteur, le rayon dans lequel le ballon
    /// qui redescend compte, et la planche derrière lui (sa distance à la ligne de fond, sa demi-largeur, son bas, son haut).
    static let hoopY = length - 1.7
    static let hoopHigh = 3.05
    static let ring = 0.95
    static let boardY = length - 0.75
    static let boardHalf = 1.9
    static let boardLow = 2.7
    static let boardTop = 4.8
    /// La raquette (au basket) : la zone où le jeu se fige pour armer le tir. Sa demi-largeur, sa profondeur depuis
    /// la ligne de fond, et la bande sous le panier où l'on ne tire plus.
    static let paintHalf = 5.0
    static let paintDeep = 12.0
    static let paintNear = 3.2
    /// Au-delà de cette distance du panier, un tir vaut trois points.
    static let arc = 13.0
    /// La salle de basket : le ballon ne sort pas aux lignes. Les panneaux, à cette distance derrière chaque ligne,
    /// renvoient un ballon bas (sous `boardHigh`) ; plus haut, il part dans les gradins, qui montent de `rise` mètre
    /// par mètre sur cette profondeur, et le public le renvoie. Mais un ballon claqué qui y arrive plus vite que
    /// `smash` les traverse, et la partie est finie.
    static let boards = 3.0
    static let boardHigh = 1.8
    static let rise = 0.7
    static let terraces = 9.0
    static let smash = 17.0
    /// Les défis. Le mur : cinq joueurs en ligne, à cette distance de la ligne de fond. Le colosse : lequel des
    /// joueurs, son rayon, la hauteur jusqu'où il touche le ballon, son allure. Le vent : l'accélération de côté
    /// qu'il donne au ballon en l'air (vent de travers, puis bourrasques), et la part qui reste au sol. La pluie :
    /// les freins de l'herbe, l'adhérence, et l'accélération des joueurs, qui glissent aussi. La Lune : la pesanteur
    /// et la vitesse du saut.
    static let wallBack = 16.0
    static let giantAt = 3
    static let giantBody = 1.0
    static let giantHead = 3.6
    static let giantPace = 0.85
    static let breeze = 5.0
    static let gust = 8.0
    static let windLow = 0.4
    static let wetDrag = 0.2
    static let wetBrake = 0.5
    static let wetGrip = 12.0
    static let wetKeep = 0.5
    static let wetTurn = 24.0
    static let moonGravity = 11.0
    static let moonJump = 10.5
    /// La surface de réparation : sa demi-largeur et sa profondeur.
    static let boxHalf = goal + 4.5
    static let boxDeep = 9.5

    // Le match (deux équipes, un chrono) : on est toujours le ballon, mais on a des coéquipiers, et un but à défendre.
    // Sept joueurs de champ et un gardien de chaque côté. En face : deux attaquants qui attendent dans notre camp (ils
    // ne reviennent pas presser au-delà de `frontLine`), trois milieux, deux défenseurs. L'équipe d'en face ne dégage
    // plus en touche : celui qui touche le ballon l'envoie vers notre but (un long ballon), et de près il frappe, du
    // côté que notre gardien laisse ouvert. Pendant ce vol le ballon est sonné, mais pas tout à fait : il répond encore
    // un peu au doigt (`versusGrip`), de quoi se dévier du cadre.
    // Les nôtres : deux défenseurs qui marquent chacun son attaquant, du côté du ballon, pour couper les longs ballons ;
    // trois milieux et deux attaquants. Quand le ballon est perdu (sonné), les plus proches courent le chercher et le
    // relancent vers l'avant ; quand on l'a, ils font écran sur ceux qui nous pressent ; et si on roule jusqu'à eux,
    // ils nous relaient (une passe). Notre gardien arrête et relance loin, et sa relance ne peut pas être reprise de
    // volée. Une sortie n'arrête plus la partie : c'est une remise en jeu.
    // Leur gardien est plus fort qu'en solo : il plonge au bon moment et couvre son but ; on le bat de côté, quand il a
    // suivi le ballon vers un poteau, ou en pleine lucarne (au-dessus de `versusDive`, sous la barre).

    /// La durée d'un match, en secondes de jeu.
    static let full = 60.0
    /// Combien de joueurs de champ dans chaque équipe.
    static let versusPlayers = 7
    /// Les postes de l'équipe d'en face en match : deux attaquants dans notre camp, trois milieux, deux défenseurs
    /// (les trois derniers postes ne servent pas).
    static let versusSpots: [(x: Double, y: Double)] = [(-6, 17), (6, 20), (0, 40), (-12, 44), (12, 44), (-6, 57), (6, 57), (-13, 58), (13, 58), (0, 60)]
    /// Les postes de nos coéquipiers : deux défenseurs (chacun marque l'attaquant d'en face de même numéro), trois
    /// milieux, deux attaquants. Notre gardien est le dernier des nôtres.
    static let mateSpots: [(x: Double, y: Double)] = [(-6, 11), (6, 13), (0, 30), (-12, 36), (12, 36), (-7, 54), (7, 58)]
    static let guardAt = mateSpots.count
    /// L'allure d'un coéquipier.
    static let matePace = 13.0
    /// Un défenseur se tient à cette distance de son attaquant, du côté du ballon.
    static let markGap = 2.2
    /// Combien des nôtres courent sur un ballon perdu (les plus proches de là où il va).
    static let fetchers = 2
    /// L'écran : un coéquipier va au contact d'un adversaire debout à moins de `blockNear` du ballon et à moins de
    /// `blockReach` de lui ; touché, l'adversaire reste à terre `blockDown` seconde, et le coéquipier ne refait pas
    /// d'écran avant `blockRest` (plus `blockRestMore` par rang).
    static let blockNear = 11.0
    static let blockReach = 9.0
    static let blockDown = 1.3
    static let blockRest = 6.0
    static let blockRestMore = 0.4
    /// Après une passe, les nôtres laissent filer le ballon pendant ce temps (pas de passes en chaîne).
    static let relayTime = 1.5
    /// Notre gardien : son allure sur sa ligne, la vitesse de son plongeon contre la plus faible équipe, ce qu'il
    /// perd à chaque rang, son minimum, et la hauteur jusqu'où il arrête en plongeant.
    static let guardPace = 7.0
    static let guardDive = 5.2
    static let guardLess = 0.3
    static let guardLeast = 2.5
    static let guardHigh = 2.0
    /// Il part quand le ballon est à ce temps de sa ligne (contre la plus faible équipe), ce qu'il perd à chaque rang,
    /// son minimum.
    static let guardSees = 0.45
    static let guardSeesLess = 0.0
    static let guardSeesLeast = 0.3
    /// Après sa relance, il peut de nouveau arrêter au bout de `guardReady`, et ceux d'en face ne touchent pas le
    /// ballon pendant `guardClear`.
    static let guardReady = 0.5
    static let guardClear = 1.4
    /// Leurs deux attaquants ne pressent le ballon qu'en deçà de cette ligne : au-delà, ils attendent.
    static let frontLine = 34.0
    /// Une frappe adverse : sa vitesse contre la plus faible équipe, ce qu'ajoute chaque rang, son maximum, à quelle
    /// distance du poteau elle vise (d'une fois à l'autre, plus ou moins près), ce que chaque rang ajoute à sa
    /// hauteur, et la hauteur qu'elle ne dépasse jamais (la barre est à 2,3).
    static let strikePace = 19.0
    static let strikeMore = 0.7
    static let strikeMost = 27.0
    static let strikeIns = [1.8, 0.6, 1.2, 0.3]
    static let strikeHigh = 0.05
    static let strikeTop = 2.2
    /// À moins de ça de notre but, un adversaire frappe au lieu d'allonger ; chaque rang frappe d'un peu plus loin.
    static let shootFrom = 26.0
    static let shootMore = 0.5
    /// Un long ballon reste sonné ce temps-là après être retombé, plus ce qu'ajoute chaque rang.
    static let longDaze = 0.2
    static let longDazeMore = 0.06
    /// La part de contrôle qui reste au ballon sonné, en match.
    static let versusGrip = 0.2
    /// En match, l'équipe de rang r court et presse comme celle du niveau `versusBase + r × versusSlope` du solo.
    static let versusBase = 3.0
    static let versusSlope = 0.4
    /// Leur gardien : la hauteur jusqu'où il arrête en plongeant, son allure sur sa ligne (et ce qu'ajoute chaque
    /// rang), la vitesse de son plongeon (de même, jusqu'à `versusLeapMost`).
    static let versusDive = 1.9
    static let versusKeeper = 5.0
    static let versusKeeperMore = 0.3
    static let versusLeap = 6.5
    static let versusLeapMore = 0.45
    static let versusLeapMost = 11.5
    /// Un long ballon retombe à cette distance de notre but, en `longTime` seconde, et s'y écrase (il ne garde que
    /// `longKeep` de sa vitesse).
    static let longAt = 18.0
    static let longTime = 0.8
    static let longKeep = 0.35
    /// En match, la jauge de feu monte moins vite (une frappe de feu y vaut presque un but).
    static let versusFire = 0.5

    /// Les postes de l'équipe, du plus avancé au plus reculé (le ballon engage au centre).
    static let spots: [(x: Double, y: Double)] = [(0, 43), (-10, 45), (10, 45), (0, 50), (-14, 52), (14, 52), (-5.5, 56), (5.5, 56), (-12, 60), (12, 60)]
    /// Le gardien est le dernier acteur.
    static let keeperAt = spots.count
    /// Le caractère de chaque joueur de champ, pour que l'équipe ne bouge pas comme un seul homme : son allure (autour
    /// de 1), de combien son poste suit le ballon en travers et en long, la vivacité avec laquelle il le suit, l'avance
    /// qu'il prend en pressant (autour de 1), le rayon et le rythme de ses petits pas sur place, leur décalage, et le
    /// côté par lequel il arrive sur le ballon. Les moyennes sont celles de l'équipe d'avant : elle n'est ni plus
    /// forte ni plus faible, seulement moins mécanique.
    typealias Quirk = (pace: Double, slideX: Double, slideY: Double, react: Double, lead: Double, roam: Double, beat: Double, phase: Double, flank: Double)
    static let quirks: [Quirk] =
        [(1.0, 0.12, 0.52, 3.45, 0.95, 1.58, 1.86, 0.38, -0.93),
         (0.97, 0.13, 0.23, 2.68, 0.88, 0.72, 1.25, 4.41, -1.07),
         (1.07, 0.2, 0.49, 3.19, 1.12, 1.02, 1.66, 4.06, -1.23),
         (0.95, 0.29, 0.3, 1.78, 1.07, 1.36, 1.55, 6.24, 0.75),
         (1.05, 0.13, 0.26, 1.77, 0.85, 0.75, 1.54, 5.16, -1.04),
         (1.01, 0.16, 0.25, 2.2, 1.01, 1.09, 1.4, 1.79, -0.71),
         (0.95, 0.24, 0.31, 3.57, 0.99, 0.64, 1.82, 2.42, -0.31),
         (1.04, 0.31, 0.47, 2.84, 1.16, 1.27, 1.94, 4.2, 1.04),
         (0.94, 0.23, 0.27, 2.51, 1.09, 1.36, 1.42, 0.14, -1.17),
         (1.02, 0.19, 0.4, 3.3, 0.87, 1.17, 1.63, 2.9, -0.14)]

    /// L'équipe du k-ième engagement : de plus en plus de joueurs, de plus en plus rapides.
    /// Ce que vaut l'équipe d'un niveau. `zone` : un joueur sort aussi quand le ballon passe à moins de ça de son poste.
    /// `reach` : la portée d'un tacle. `lead` : l'avance qu'il prend sur le ballon (en secondes). `down` : le temps
    /// qu'il passe à terre après un tacle.
    typealias Wave = (players: Int, pace: Double, press: Int, keeper: Double, slides: Bool, zone: Double, reach: Double, lead: Double, down: Double)

    /// Le premier niveau laisse apprendre. Ensuite ça devient vraiment dur, et vite : l'équipe est au complet dès le
    /// cinquième niveau, presse à trois d'entrée puis à six, anticipe, tacle de loin, se relève vite, et vers le huitième
    /// niveau elle court aussi vite que le ballon (qui roule plus vite et saute plus librement qu'au début du jeu).
    /// L'équipe d'un niveau dans un sport (la même pour l'instant).
    static func wave(_ k: Int, _ sport: Sport) -> Wave { wave(k) }

    static func wave(_ k: Int) -> Wave {
        let n = Double(k)
        let pace = k <= 8 ? 11.0 + 1.25 * n : min(25.0, 21.0 + 0.4 * (n - 8))
        return (min(10, 6 + k), pace, min(6, 2 + (k + 2) / 2), min(16.0, 5.5 + 0.9 * n), k >= 1,
                min(16.0, 9.0 + 0.8 * n), min(8.0, 4.6 + 0.4 * n), min(0.6, 0.34 + 0.03 * n), max(0.25, 0.55 - 0.04 * n))
    }

    /// Avant le premier geste, en jeu, après un but (le temps de la célébration), terminé (le ballon est sorti),
    /// figé dans la surface le temps d'armer la frappe.
    enum State: Int { case ready, play, goal, over, aim }

    enum Action {
        case jump
        /// Un coup de doigt : direction (dx, dy) de longueur 1, force de 0 à 1.
        case swipe(dx: Double, dy: Double, power: Double)
        /// Le doigt qui balaie l'écran : à chaque mouvement, le ballon reçoit l'élan (dx, dy), en mètres par seconde.
        /// Plusieurs élans se suivent pendant un même geste : le ballon accélère et tourne avec le doigt.
        case nudge(dx: Double, dy: Double)
        /// La frappe, quand le jeu est figé dans la surface : un angle (0 = tout droit, en radians) et une force de 0 à 1.
        case shoot(angle: Double, power: Double)
    }

    enum Event {
        case swipe, jump, land, post, kick, tackle, slide, dive, caught, thrown, goal, kickoff, out
        /// En match : un but encaissé, le coup de sifflet final, une remise en jeu, une passe d'un coéquipier, une
        /// frappe adverse vers notre but, l'écran d'un coéquipier sur un adversaire, un ballon perdu qu'un coéquipier
        /// récupère.
        case conceded, whistle, restart, pass, strike, screen, recovered
        /// Une frappe de feu part ; elle renverse un joueur ou le gardien ; une frappe reçoit de l'effet.
        case blaze, knock, curl
        /// Au basket : le ballon retombe dans le public, qui le renvoie.
        case crowd
        /// Le jeu se fige dans la surface ; la frappe part.
        case aim, shot
        /// Un geste réussi et les points qu'il rapporte.
        case trick(Trick, Int)
    }

    var t = 0.0
    var state = State.ready
    var x = 0.0
    var y = Match.length / 2
    var vx = 0.0
    var vy = 0.0
    var h = 0.0
    var vh = 0.0
    /// Le gardien tient le ballon.
    var held = false
    var cool = 0.0
    var st: [ActorState]
    var goals = 0
    /// Le score : les points gagnés par les buts et les gestes.
    var points = 0
    /// Les gestes enchaînés : chacun compte double, triple… tant qu'on enchaîne.
    var combo = 0
    var comboLeft = 0.0
    var tricks: [Trick: Int] = [:]
    var pause = 0.0
    /// Le ballon est dans le filet.
    var net = false
    /// Temps depuis l'engagement.
    var since = 0.0
    /// Où était le ballon au dernier coup de doigt.
    var swipeY = Match.length / 2
    /// Le ballon vient de toucher le poteau.
    var postLeft = 0.0
    /// Le ballon vient d'être dégagé… et il a frôlé la ligne.
    var peril = 0.0
    var edge = false
    var kicks = 0
    /// Le réglage du joueur : la vitesse du ballon (1 = normale).
    var pace = 1.0
    /// Le tutoriel : l'équipe d'en face ne bouge pas, et sortir du terrain ne coûte rien.
    var calm = false
    /// La frappe est disponible : en entrant dans la surface, puis chaque fois que le ballon y décolle
    /// (un saut, un dégagement, un tacle) — c'est la reprise de volée. Pas après une relance du gardien.
    var armed = true
    /// Le ballon vient d'être frappé, et avec quelle force.
    var shotLeft = 0.0
    /// La dernière frappe est partie en l'air (une reprise de volée).
    var shotAir = false
    /// Temps avant de pouvoir armer une nouvelle frappe.
    var aimRest = 0.0
    /// Sonné par un dégagement ou un tacle : le ballon ne répond plus au doigt pendant ce temps.
    var stun = 0.0
    /// Le sport de cette partie.
    var sport = Sport.foot
    /// Au basket, les points marqués : deux par panier, trois de loin.
    var tally = 0
    /// D'où est parti le dernier tir : sa distance au panier (pour les trois points).
    var shotFar = 0.0
    /// Le ballon est monté à travers l'anneau par en dessous (un saut sous le panier) : en retombant, il ne marque pas.
    var below = false
    /// Temps avant qu'un autre joueur puisse claquer le ballon : une seule claque à la fois.
    var slap = 0.0
    /// La jauge de feu, de 0 à 1 : elle monte avec le temps de jeu et les gestes réussis, et donne de la puissance aux
    /// frappes. Pleine, la prochaine frappe est une frappe de feu.
    var gauge = 0.0
    /// La frappe en vol est une frappe de feu : elle renverse ceux qu'elle touche au lieu d'être arrêtée.
    var blaze = false
    /// L'effet donné à la frappe en vol (accélération de côté, vers la droite si positif), et ce qu'il l'a déjà fait tourner.
    var spin = 0.0
    var bent = 0.0
    /// Un saut demandé alors que le ballon ne pouvait pas décoller (encore en l'air) : il part dès qu'il touche la pelouse,
    /// si c'est dans ce délai.
    var wish = 0.0
    var shotPower = 0.0
    var throwCount = 0
    /// En match : la force de l'équipe d'en face (elle ne change pas pendant le match), les buts encaissés, le temps
    /// de jeu qui reste.
    var rank = 0
    var against = 0
    var clock = Match.full
    /// Nos coéquipiers, puis notre gardien (vides hors match).
    var mates: [ActorState] = []
    /// Le ballon est dans notre filet.
    var own = false
    /// Un long ballon est en l'air, et voici où il retombera.
    var lofted = false
    var landX = 0.0
    var landY = 0.0
    /// Le temps pendant lequel les nôtres laissent filer le ballon (il vient d'être passé).
    var relay = 0.0
    var events: [Event] = []

    init() {
        st = Match.lineUp(wait: 0, wall: false, versus: false)
    }

    /// Une partie d'un sport donné : l'équipe à ses postes, le ballon à sa place d'engagement.
    /// (En match, `rank` est la force de l'équipe d'en face.)
    init(sport: Sport, rank: Int = 0) {
        self.sport = sport
        self.rank = rank
        st = Match.lineUp(wait: 0, wall: false, versus: sport.versus)
        if sport.versus { mates = Match.mateLine() }
        y = startY
    }

    /// Où le ballon est remis en jeu : au centre.
    var startY: Double { Match.length / 2 }

    /// Le poste du joueur i. Quand l'équipe fait le mur, les cinq premiers se mettent en ligne en travers du terrain.
    static func spot(_ i: Int, wall: Bool) -> (x: Double, y: Double) {
        if wall, i < 5 { return (x: Double(i - 2) * 6.0, y: length - wallBack) }
        return spots[i]
    }

    /// Les défis du niveau en cours, un bit par défi (aucun pendant le tutoriel).
    /// (Un match n'a pas de défi.)
    var twist: Int { calm || versus ? 0 : Twist.mask(round) }
    func has(_ twist: Twist) -> Bool { self.twist & twist.bit != 0 }
    /// La pesanteur et la vitesse du saut de ce niveau.
    var weight: Double { has(.moon) ? Match.moonGravity : Match.gravity }
    var leap: Double { has(.moon) ? Match.moonJump : Match.jump }
    /// Le vent de ce niveau : l'accélération de côté qu'il donne au ballon en l'air (vers la droite si positif).
    /// Le vent de travers souffle d'un côté, un niveau sur deux ; les bourrasques tournent sans arrêt.
    var wind: Double {
        if has(.gale) { return Match.gust * sin(t * 0.8) }
        if has(.wind) { return round % 2 == 0 ? Match.breeze : -Match.breeze }
        return 0
    }

    private static func lineUp(wait: Double, wall: Bool, versus: Bool) -> [ActorState] {
        var all = spots.indices.map { i -> ActorState in
            let spot = versus ? versusSpots[i] : Match.spot(i, wall: wall)
            var s = ActorState()
            s.x = spot.x
            s.y = spot.y
            s.ax = spot.x
            s.ay = spot.y
            s.cool = wait
            return s
        }
        var keeper = ActorState()
        keeper.y = length - 0.9
        keeper.fx = 1
        keeper.fy = 0
        all.append(keeper)
        return all
    }

    /// Les nôtres, en match : les coéquipiers à leurs postes, puis le gardien sur sa ligne.
    private static func mateLine() -> [ActorState] {
        var all = mateSpots.map { spot -> ActorState in
            var s = ActorState()
            s.x = spot.x
            s.y = spot.y
            s.ax = spot.x
            s.ay = spot.y
            s.fy = 1
            return s
        }
        var guardian = ActorState()
        guardian.y = 0.9
        guardian.fx = 1
        guardian.fy = 0
        all.append(guardian)
        return all
    }

    /// Tant que le joueur n'a pas fait son premier geste, personne ne bouge.
    var live: Bool { state == .play }
    /// Un match : deux équipes, un chrono, un but à défendre.
    var versus: Bool { sport.versus }
    /// La force de l'équipe d'en face : en match, celle de l'adversaire du jour ; sinon elle monte à chaque but.
    var tier: Int { versus ? Int(Match.versusBase + Double(rank) * Match.versusSlope) : goals }
    /// L'équipe d'en face à cet instant. En match elle joue à sept, et son gardien a sa propre allure.
    var squad: Wave {
        var wave = Match.wave(tier, sport)
        if versus {
            wave.players = Match.versusPlayers
            wave.keeper = Match.versusKeeper + Match.versusKeeperMore * Double(rank)
        }
        return wave
    }
    /// Combien de joueurs de champ sont sur le terrain en ce moment.
    var players: Int { squad.players }
    /// Le niveau en cours : le premier, puis un de plus à chaque but.
    var level: Int { round + 1 }
    var team: Team { Team.at(round) }
    /// La manche en cours : le nombre de buts marqués, sauf pendant la célébration d'un but, où c'est encore la
    /// manche d'avant. L'équipe suivante (son maillot, son défi) n'entre qu'à l'engagement, pas à l'instant du but.
    /// (En match, c'est l'adversaire du jour, du début à la fin.)
    var round: Int { versus ? rank : (state == .goal ? max(0, goals - 1) : goals) }

    // MARK: Un soixantième de seconde

    mutating func step(_ action: Action?) {
        if state == .aim {
            // Tout est figé : on attend la frappe, aussi longtemps qu'il faut.
            if case .shoot(let angle, let power)? = action { shoot(angle, power) }
            return
        }
        t += Match.dt
        if action != nil, state == .ready { state = .play }
        if state == .goal {
            pause -= Match.dt
            if pause <= 0 { kickoff() }
        }
        let live = self.live
        if live { since += Match.dt }
        // La jauge de feu monte tant qu'on joue (pas pendant le tutoriel).
        if live, !calm { gauge = min(1, gauge + Match.dt / Match.fill * (versus ? Match.versusFire : 1)) }
        // Une frappe ne reste « en vol » que deux secondes : après, plus d'effet ni de feu.
        if shotLeft <= 0 {
            spin = 0
            blaze = false
        }
        if comboLeft > 0 { comboLeft -= Match.dt }
        if postLeft > 0 { postLeft -= Match.dt }
        if shotLeft > 0 { shotLeft -= Match.dt }
        if aimRest > 0 { aimRest -= Match.dt }
        if stun > 0 { stun -= Match.dt }
        if slap > 0 { slap -= Match.dt }

        // Le geste du joueur
        if cool > 0 { cool -= Match.dt }
        // Le saut répond toujours, même juste après un contact. Demandé en l'air, il est gardé un instant et part dès
        // que le ballon touche la pelouse ; le petit rebond d'une retombée ne l'empêche pas.
        if wish > 0 { wish -= Match.dt }
        if case .jump? = action, state == .play { wish = Match.patience }
        // En match, un ballon sonné ne saute pas.
        if versus, stun > 0 { wish = 0 }
        if wish > 0, state == .play, !held, h <= 0.02 || (h < 0.6 && abs(vh) < 4.5) {
            wish = 0
            vh = leap
            // Un ballon qui décolle dans la surface peut être repris de volée (sauf juste après une relance du gardien).
            // Au basket, un saut ne rend pas le tir : il faut ressortir de la ligne à trois points.
            if aimRest <= 0, sport != .basket { armed = true }
            events.append(.jump)
        }
        // (En match, une frappe adverse en vol répond encore un peu au doigt : on peut la dévier. Pas un long ballon.)
        let dazed = stun > 0
        let grip = dazed ? Match.versusGrip : 1.0
        if let action, state == .play, !held, !dazed || (versus && !lofted) {
            switch action {
            case .jump:
                break
            case .swipe(let dx, let dy, let power):
                if cool <= 0 {
                    let gain = (h <= 0.02 ? 1.0 : Match.air) * pace * grip
                    let push = (Match.pushMin + (Match.pushMax - Match.pushMin) * power) * gain
                    let before = hypot(vx, vy)
                    if h <= 0.02 {
                        // Au sol, le ballon repart dans le sens du doigt : ce qu'il avait de travers est effacé, il ne
                        // dérape pas (sauf sous la pluie, où il en garde une part).
                        let dot = vx * dx + vy * dy
                        let along = max(0, dot), keep = has(.rain) ? Match.wetKeep : 0
                        let sx = vx - dx * dot, sy = vy - dy * dot
                        vx = dx * along + sx * keep
                        vy = dy * along + sy * keep
                    }
                    vx += dx * push
                    vy += dy * push
                    // Le doigt ne fait pas dépasser la vitesse maximale (mais ne freine pas un ballon dégagé).
                    let after = hypot(vx, vy)
                    let limit = max(Match.top * pace, before)
                    if after > limit {
                        vx *= limit / after
                        vy *= limit / after
                    }
                    cool = Match.rest
                    swipeY = y
                    events.append(.swipe)
                }
            case .nudge(let dx, _) where !dazed && shotLeft > 0 && hypot(vx, vy) > (sport == .basket ? 4 : 10):
                // La frappe vole encore : un balayage de côté lui donne de l'effet, elle tourne dans ce sens.
                let before = spin
                spin = max(-Match.curve, min(Match.curve, spin + dx * 1.2))
                if abs(before) < 6, abs(spin) >= 6 { events.append(.curl) }
            case .nudge(let dx, let dy):
                let far = hypot(dx, dy)
                if far > 0 {
                    let push = far * (h <= 0.02 ? 1.0 : Match.air) * pace * grip
                    let ux = dx / far, uy = dy / far
                    let before = hypot(vx, vy)
                    if h <= 0.02 {
                        // Au sol, ce que le ballon avait de travers s'efface à mesure que le doigt pousse : il tourne, il ne dérape pas.
                        let along = vx * ux + vy * uy
                        let keep = max(0, 1 - push / (has(.rain) ? Match.wetGrip : Match.grip))
                        vx = ux * along + (vx - ux * along) * keep
                        vy = uy * along + (vy - uy * along) * keep
                    }
                    vx += ux * push
                    vy += uy * push
                    // Le doigt ne fait pas dépasser la vitesse maximale (mais ne freine pas un ballon dégagé).
                    let after = hypot(vx, vy)
                    let limit = max(Match.top * pace, before)
                    if after > limit {
                        vx *= limit / after
                        vy *= limit / after
                    }
                    swipeY = y
                    if cool <= 0 {
                        cool = Match.hush
                        events.append(.swipe)
                    }
                }
            case .shoot(let angle, let power):
                // Hors de la surface, on frappe d'où on veut (le doigt posé, tiré en arrière puis relâché).
                if aimRest <= 0, !dazed { shoot(angle, power) }
            }
        }
        // L'effet : la frappe tourne sans perdre de vitesse, de moins en moins fort.
        if shotLeft > 0, spin != 0, !held {
            let speed = hypot(vx, vy)
            if speed > 6 {
                let turn = spin * Match.dt
                let nx = vx + vy / speed * turn, ny = vy - vx / speed * turn
                let after = hypot(nx, ny)
                vx = nx / after * speed
                vy = ny / after * speed
                bent += abs(turn)
            }
            spin *= exp(-0.6 * Match.dt)
        }

        if !held {
            let ground = h <= 0.02 && vh <= 0
            if !ground {
                vh -= weight * Match.dt
                h += vh * Match.dt
                if h <= 0 {
                    h = 0
                    if vh < -5 {
                        vh = -vh * 0.3
                        events.append(.land)
                    } else {
                        vh = 0
                    }
                    if lofted {
                        // Un long ballon s'écrase en retombant : il ne roule pas jusqu'au but.
                        lofted = false
                        vx *= Match.longKeep
                        vy *= Match.longKeep
                    }
                }
            } else {
                let speed = hypot(vx, vy)
                if speed > 0 {
                    let wet = has(.rain)
                    let slower = max(0, speed * exp(-(wet ? Match.wetDrag : Match.drag) * Match.dt) - (wet ? Match.wetBrake : Match.brake) * Match.dt)
                    vx *= slower / speed
                    vy *= slower / speed
                }
            }
            // Le vent pousse le ballon de côté : franchement en l'air, un peu au sol. Une frappe en vol le fend.
            if live, shotLeft <= 0 { vx += wind * (ground ? Match.windLow : 1) * Match.dt }
            x += vx * Match.dt
            y += vy * Match.dt
        }

        // L'équipe
        let wave = squad
        var nearest: [(d: Double, i: Int)] = []
        // En match, chacun tient son rôle : leurs deux attaquants ne reviennent pas presser au-delà de leur ligne.
        let front = versus && y > Match.frontLine
        for i in 0..<wave.players where st[i].mode == 0 && !(front && i < 2) {
            let dx = x - st[i].x, dy = y - st[i].y
            nearest.append((dx * dx + dy * dy, i))
        }
        nearest.sort { $0.d < $1.d || ($0.d == $1.d && $0.i < $1.i) }
        let chasing = nearest.prefix(wave.press).map { $0.i }
        for i in 0..<wave.players {
            var s = st[i]
            if s.cool > 0 { s.cool -= Match.dt }
            player(i, &s, live: live && !calm, chasing: chasing, wave: wave)
            st[i] = s
        }
        // Deux joueurs debout ne se marchent pas dessus : ils s'écartent l'un de l'autre.
        for i in 0..<wave.players where st[i].mode == 0 {
            for j in (i + 1)..<max(i + 1, wave.players) where st[j].mode == 0 {
                var dx = st[j].x - st[i].x, dy = st[j].y - st[i].y
                let d2 = dx * dx + dy * dy
                if d2 < 1.0 {
                    var dist = d2.squareRoot()
                    var push = (1.0 - dist) / 2
                    if dist < 1e-6 {
                        dx = 1; dy = 0; dist = 1; push = 0.5
                    }
                    st[i].x -= dx / dist * push
                    st[i].y -= dy / dist * push
                    st[j].x += dx / dist * push
                    st[j].y += dy / dist * push
                }
            }
        }
        // Le gardien (au basket, le pivot sous le panier)
        var k = st[Match.keeperAt]
        if k.cool > 0 { k.cool -= Match.dt }
        keeper(&k, live: live && !calm, pace: wave.keeper)
        st[Match.keeperAt] = k
        if versus {
            // Les nôtres : les coéquipiers, puis le gardien.
            if relay > 0 { relay -= Match.dt }
            // Un ballon perdu (sonné) : les plus proches de là où il va courent le chercher.
            var fetch: [Int] = []
            if live, stun > 0, !held {
                let fx = lofted ? landX : x + vx * 0.3, fy = lofted ? landY : y + vy * 0.3
                var order: [(d: Double, j: Int)] = []
                for j in 0..<Match.guardAt where mates[j].cool <= 0 {
                    let dx = mates[j].x - fx, dy = mates[j].y - fy
                    order.append((dx * dx + dy * dy, j))
                }
                order.sort { $0.d < $1.d || ($0.d == $1.d && $0.j < $1.j) }
                fetch = order.prefix(Match.fetchers).map { $0.j }
            }
            var claimed: Set<Int> = []
            for j in 0..<Match.guardAt {
                var s = mates[j]
                if s.cool > 0 { s.cool -= Match.dt }
                if s.timer > 0 { s.timer -= Match.dt }
                mate(j, &s, live: live, fetching: fetch.contains(j), claimed: &claimed)
                mates[j] = s
            }
            var g = mates[Match.guardAt]
            if g.cool > 0 { g.cool -= Match.dt }
            guardian(&g, live: live)
            mates[Match.guardAt] = g
        }

        if held { return }
        if net {
            // Le ballon finit sa course dans le filet (le nôtre, quand on vient d'encaisser).
            vx *= 0.9
            vy *= 0.9
            let side = Match.goal - Match.ball
            x = max(-side, min(side, x))
            if own {
                y = max(y, -2.0)
            } else {
                y = min(y, Match.length + 2.0)
            }
            return
        }
        if !live { return }
        if versus {
            // Le chrono ne tourne que pendant le jeu. Au bout du temps, coup de sifflet final (une frappe en vol
            // finit sa course).
            clock -= Match.dt
            if clock <= 0, shotLeft <= 0 {
                clock = 0
                state = .over
                events.append(.whistle)
                return
            }
        }
        // Un dégagement rattrapé au bord de la ligne : un sauvetage.
        if peril > 0 {
            peril -= Match.dt
            if abs(x) > Match.width / 2 - 1.5 || y < 1.5 { edge = true }
            if peril <= 0, edge { score(.save) }
        }
        // La surface : on y entre, le jeu se fige et on arme sa frappe. Une frappe par passage.
        // Une frappe partie de loin ne s'arrête pas en entrant dans la surface : tant qu'elle vole, rien ne se fige, et
        // elle n'offre pas de seconde frappe en y arrivant.
        if sport == .basket {
            // Au basket, le jeu se fige dès que le ballon est à portée de tir : à l'intérieur de la ligne à trois points,
            // où qu'il soit, même en l'air ou dans les gradins derrière le panier. Un tir par passage : il faut ressortir
            // de la ligne (ou se faire claquer par un défenseur) pour en avoir un autre.
            let far = hypot(x, y - Match.hoopY)
            if !armed, shotLeft <= 0, far > Match.arc + 2.5 { armed = true }
            if armed, aimRest <= 0, shotLeft <= 0, far < Match.arc, far > 2.5 {
                armed = false
                state = .aim
                events.append(.aim)
                return
            }
        } else {
            if !armed, shotLeft <= 0, y < Match.length - Match.boxDeep - 2.5 { armed = true }
            if armed, aimRest <= 0, shotLeft <= 0, y > Match.length - Match.boxDeep, y < Match.length - 1.5, abs(x) < Match.boxHalf {
                armed = false
                state = .aim
                events.append(.aim)
                return
            }
        }
        if sport == .basket {
            if basket() { return }
        } else {
        // Les poteaux
        if h < Match.bar {
            if bounce(-Match.goal, Match.length, 0.16, 0.7) {
                postLeft = 1.2
                events.append(.post)
            }
            if bounce(Match.goal, Match.length, 0.16, 0.7) {
                postLeft = 1.2
                events.append(.post)
            }
        }
        // Le but (sous la barre)
        if y > Match.length + Match.ball * 0.6, abs(x) < Match.goal, h < Match.bar {
            net = true
            // (En match, un but vaut toujours la même chose : c'est le score des deux équipes qui compte.)
            let scale = versus ? 1 : 1 + 0.25 * Double(goals)
            score(.goal, scale)
            if abs(x) > Match.goal - 1.1, h > 1.3 { score(.corner, scale) }
            if shotLeft > 0, shotPower >= 0.75 { score(.rocket, scale) }
            if shotLeft > 0, shotAir { score(.volley, scale) }
            if shotLeft > 0, blaze { score(.fire, scale) }
            if shotLeft > 0, bent > 5 { score(.curl, scale) }
            if since < 3 { score(.flash, scale) }
            if postLeft > 0 { score(.post, scale) }
            goals += 1
            state = .goal
            pause = 2.4
            events.append(.goal)
            return
        }
        }
        // Au basket, pas de sortie aux lignes : les panneaux et le public renvoient le ballon. On ne perd que s'il
        // traverse le mur du fond des gradins.
        if sport == .basket, !calm {
            arena()
            return
        }
        // En match, une sortie n'arrête pas la partie : c'est une remise en jeu.
        if versus {
            restarts()
            return
        }
        // La sortie : le ballon a franchi une ligne en entier.
        if abs(x) > Match.width / 2 + Match.ball || y < -Match.ball || y > Match.length + Match.ball {
            if calm {
                // Pendant le tutoriel, le ballon revient simplement à sa place d'engagement.
                x = 0
                y = startY
                vx = 0; vy = 0; h = 0; vh = 0
                armed = true
                return
            }
            state = .over
            events.append(.out)
        }
    }

    // MARK: Les morceaux

    /// Un geste réussi : il rapporte des points, et davantage quand les gestes s'enchaînent.
    private mutating func score(_ trick: Trick, _ scale: Double = 1) {
        if trick != .goal {
            combo = comboLeft > 0 ? min(5, combo + 1) : 1
            comboLeft = 3.0
        }
        // Chaque geste réussi nourrit la jauge de feu.
        if trick != .goal, !calm { gauge = min(1, gauge + Match.spark * (versus ? Match.versusFire : 1)) }
        // (En match, les gestes ne se multiplient pas : face à dix joueurs d'entrée, ils s'enchaînent sans arrêt.)
        let gain = Int(Double(trick.points) * scale * Double(trick == .goal || versus ? 1 : max(1, combo)))
        points += gain
        tricks[trick, default: 0] += 1
        events.append(.trick(trick, gain))
    }

    /// L'engagement : le ballon au centre, chacun à son poste, et une équipe un peu plus forte.
    private mutating func kickoff() {
        state = .play
        net = false
        x = 0
        y = startY
        vx = 0; vy = 0; h = 0; vh = 0
        held = false
        since = 0
        swipeY = y
        peril = 0
        edge = false
        armed = true
        shotLeft = 0
        let theirs = versus && !own && goals > 0
        own = false
        lofted = false
        relay = 0
        st = Match.lineUp(wait: 0.8, wall: has(.wall), versus: versus)
        if versus { mates = Match.mateLine() }
        if theirs {
            // Après un but marqué, c'est l'équipe d'en face qui engage : son milieu est sur le ballon, et l'allonge aussitôt.
            st[2].x = 0
            st[2].y = Match.length / 2 + 0.7
            st[2].cool = 0
        }
        events.append(.kickoff)
    }

    /// En match : un long ballon vers nos seize mètres, où leurs attaquants attendent. Le ballon est sonné jusqu'à
    /// ce qu'il retombe, et un instant de plus.
    private mutating func longBall() {
        var tx = max(-8.0, min(8.0, x * 0.4)), ty = Match.longAt
        // Il vise celui de ses deux attaquants qui est debout, le plus près de notre but (là où il sera à l'arrivée).
        for i in 0..<2 {
            let o = st[i]
            if o.mode == 0, o.y < ty + 12, o.y < y - 6 {
                tx = o.x + o.vx * 0.4
                ty = max(6.0, o.y + o.vy * 0.4)
                break
            }
        }
        let gx = tx - x, gy = ty - y
        var gap = hypot(gx, gy)
        if gap == 0 { gap = 1 }
        let speed = max(10.0, min(60.0, gap / Match.longTime))
        let time = gap / speed
        vx = gx / gap * speed
        vy = gy / gap * speed
        vh = 0.5 * Match.gravity * time
        h = max(h, 0.03)
        stun = time + Match.longDaze + Match.longDazeMore * Double(rank)
        lofted = true
        landX = tx
        landY = ty
    }

    /// En match : notre but (ses poteaux, le but encaissé) et les remises en jeu, à la place de la fin de partie.
    private mutating func restarts() {
        if h < Match.bar {
            if bounce(-Match.goal, 0, 0.16, 0.7) { events.append(.post) }
            if bounce(Match.goal, 0, 0.16, 0.7) { events.append(.post) }
        }
        // Le but encaissé (sous la barre).
        if y < -Match.ball * 0.6, abs(x) < Match.goal, h < Match.bar {
            net = true
            own = true
            against += 1
            state = .goal
            pause = 2.4
            combo = 0
            comboLeft = 0
            events.append(.conceded)
            return
        }
        if y > Match.length + Match.ball {
            // Sortie derrière leur but : leur gardien a le ballon et relance.
            held = true
            st[Match.keeperAt].mode = 3
            st[Match.keeperAt].timer = 0.8
            shotLeft = 0
            events.append(.restart)
        } else if y < -Match.ball {
            // Sortie derrière notre but : notre gardien relance.
            held = true
            mates[Match.guardAt].mode = 3
            mates[Match.guardAt].timer = 0.6
            shotLeft = 0
            events.append(.restart)
        } else if abs(x) > Match.width / 2 + Match.ball {
            // La touche : le ballon est remis sur la ligne, à l'arrêt, et ceux d'en face attendent un instant.
            x = (Match.width / 2 - 0.6) * (x > 0 ? 1 : -1)
            vx = 0; vy = 0; vh = 0; h = 0
            stun = 0
            shotLeft = 0
            for i in Match.spots.indices { st[i].cool = max(st[i].cool, 1.0) }
            events.append(.restart)
        }
    }

    /// Un coéquipier. Il tient son poste (qui suit un peu le ballon) ; les deux défenseurs, eux, marquent chacun son
    /// attaquant, du côté du ballon, pour couper les longs ballons. Quand le ballon est perdu (sonné), les plus
    /// proches courent le chercher : celui qui le touche le contrôle et le relance vers l'avant. Quand on a le ballon,
    /// il fait écran : il va au contact d'un adversaire qui nous presse, et le met à terre un instant. Et si on roule
    /// jusqu'à lui, il nous relaie vers l'avant (une passe).
    /// (`s.timer` : le temps avant son prochain écran.)
    private mutating func mate(_ j: Int, _ s: inout ActorState, live: Bool, fetching: Bool, claimed: inout Set<Int>) {
        let spot = Match.mateSpots[j]
        var tx = 0.0, ty = 0.0, speed = Match.matePace * 0.7
        if j < 2 {
            let o = st[j]
            let bx = x - o.x, by = y - o.y
            var far = hypot(bx, by)
            if far == 0 { far = 1 }
            tx = o.x + bx / far * Match.markGap
            ty = max(3.0, o.y + by / far * Match.markGap)
            speed = Match.matePace
        } else {
            tx = spot.x + x * 0.25
            ty = max(10.0, min(Match.length - 11.0, spot.y + (y - Match.length / 2) * 0.35))
        }
        let free = live && !held && s.cool <= 0 && shotLeft <= 0
        let loose = stun > 0
        if free, fetching {
            if lofted {
                tx = landX
                ty = landY
            } else {
                tx = x + vx * 0.3
                ty = y + vy * 0.3
            }
            speed = Match.matePace
        } else if free, !loose, s.timer <= 0 {
            // L'écran : l'adversaire debout le plus proche de lui, parmi ceux qui sont près du ballon.
            var best = -1, near = Match.blockReach
            for i in 0..<Match.versusPlayers {
                let o = st[i]
                if o.mode != 0 || claimed.contains(i) || hypot(o.x - x, o.y - y) > Match.blockNear { continue }
                let d = hypot(o.x - s.x, o.y - s.y)
                if d < near {
                    best = i
                    near = d
                }
            }
            if best >= 0 {
                claimed.insert(best)
                tx = st[best].x + st[best].vx * 0.15
                ty = st[best].y + st[best].vy * 0.15
                speed = Match.matePace
                if near < 1.1 {
                    st[best].mode = 2
                    st[best].timer = Match.blockDown
                    st[best].vx = 0
                    st[best].vy = 0
                    st[best].brushed = false
                    s.timer = Match.blockRest + Match.blockRestMore * Double(rank)
                    events.append(.screen)
                }
            }
        }
        let gx = tx - s.x, gy = ty - s.y
        let gap = hypot(gx, gy)
        var wx = 0.0, wy = 0.0
        if gap > 0.15 {
            wx = gx / gap * speed
            wy = gy / gap * speed
        }
        var ax = wx - s.vx, ay = wy - s.vy
        let need = hypot(ax, ay)
        let most = Match.turn * Match.dt
        if need > most {
            ax *= most / need
            ay *= most / need
        }
        s.vx += ax
        s.vy += ay
        s.x += s.vx * Match.dt
        s.y += s.vy * Match.dt
        let run = hypot(s.vx, s.vy)
        if run > 0.3 {
            s.fx = s.vx / run
            s.fy = s.vy / run
        }
        guard free, loose || relay <= 0, hypot(x - s.x, y - s.y) < Match.body + Match.ball, h < Match.head else { return }
        // La passe : vers le coéquipier le plus proche devant lui, sinon vers l'entrée de la surface.
        var px = 0.0, py = Match.length - Match.boxDeep + 1.5
        var best = 1e9
        for k in 0..<Match.guardAt where k != j {
            let o = mates[k]
            if o.y > s.y + 5, o.y - s.y < best {
                best = o.y - s.y
                px = o.x
                py = o.y + 2
            }
        }
        let dx = px - x, dy = py - y
        var far = hypot(dx, dy)
        if far == 0 { far = 1 }
        let pace = max(15.0, min(23.0, 12.0 + 0.6 * far))
        vx = dx / far * pace
        vy = dy / far * pace
        vh = 4.5
        h = max(h, 0.03)
        if loose { events.append(.recovered) }
        stun = 0
        lofted = false
        relay = Match.relayTime
        if aimRest <= 0 { armed = true }
        s.cool = 1.6
        score(.pass)
        events.append(.pass)
    }

    /// Notre gardien : il suit le ballon sur sa ligne, plonge, attrape et relance loin devant.
    /// Modes : 0 debout, 1 en plein plongeon, 2 à terre, 3 ballon en main.
    private mutating func guardian(_ s: inout ActorState, live: Bool) {
        let line = 0.9
        let span = Match.goal - 0.5
        s.y = line
        if s.mode == 3 {
            x = s.x
            y = line + 0.5
            h = 0.9
            vx = 0; vy = 0; vh = 0
            s.timer -= Match.dt
            if s.timer <= 0 {
                let side = throwCount % 2 == 0 ? 1.0 : -1.0
                throwCount += 1
                held = false
                stun = 0
                vx = side * 2.0 - s.x * 0.5
                vy = 22.0
                vh = 9.0
                s.mode = 0
                s.cool = Match.guardReady
                // Sa relance est à nous : ceux d'en face ne peuvent pas la reprendre de volée devant lui.
                for i in 0..<Match.versusPlayers { st[i].cool = max(st[i].cool, Match.guardClear) }
                events.append(.thrown)
            }
            return
        }
        if s.mode == 1 {
            let gap = max(-span, min(span, s.ax)) - s.x
            let move = min(abs(gap), max(Match.guardLeast, Match.guardDive - Match.guardLess * Double(rank)) * Match.dt)
            s.x += gap > 0 ? move : -move
            s.timer -= Match.dt
            if s.timer <= 0 {
                s.mode = 2
                s.timer = 1.0
            }
        } else if s.mode == 2 {
            s.timer -= Match.dt
            if s.timer <= 0 { s.mode = 0 }
        } else {
            let close = live && y < 18
            let aim = close ? max(-1.6, min(1.6, (x + vx * 0.25) * 0.2)) : 0.0
            let gap = aim - s.x
            if abs(gap) > 0.02 {
                let move = min(abs(gap), Match.guardPace * Match.dt)
                s.x += gap > 0 ? move : -move
            }
            // Le plongeon : le ballon arrive vite et il est trop loin pour être rejoint en marchant.
            let sees = max(Match.guardSeesLeast, Match.guardSees - Match.guardSeesLess * Double(rank))
            if close, s.cool <= 0, vy < -3, y - line < -vy * sees, y > line {
                let landing = x + vx * (y - line) / -vy
                if abs(landing - s.x) > 0.9, abs(landing) < Match.goal + 0.5 {
                    s.mode = 1
                    s.timer = sees + 0.05
                    s.fx = landing > s.x ? 1 : -1
                    s.ax = landing
                    events.append(.dive)
                }
            }
        }
        if !held, live, s.cool <= 0, h < (s.mode == 0 ? 2.6 : (s.mode == 1 ? Match.guardHigh : Match.low)) {
            let dx = x - s.x, dy = y - line
            let reach = Match.keeperBody + Match.ball + (s.mode == 1 ? 0.25 : 0)
            if dx * dx + dy * dy < reach * reach {
                held = true
                s.mode = 3
                s.timer = 0.5
                peril = 0
                shotLeft = 0
                events.append(.caught)
            }
        }
    }

    /// La vitesse et la hauteur que donne une frappe : plus c'est fort, plus ça part vite et haut. La hauteur est celle
    /// à laquelle le ballon passera la ligne de but : au ras du sol pour une petite frappe, au-dessus de la barre pour la plus forte.
    func strike(_ angle: Double, _ power: Double) -> (vx: Double, vy: Double, vh: Double, height: Double) {
        if sport == .basket { return lob(angle, power) }
        let a = max(-1.1, min(1.1, angle)), p = max(0, min(1, power))
        // La jauge de feu donne de la puissance ; pleine, c'est une frappe de feu, bien plus rapide.
        let speed = (20.0 + 14.0 * p) * (gauge >= 1 ? Match.inferno : 1 + Match.boost * gauge)
        let vx = sin(a) * speed, vy = cos(a) * speed
        let over = max(0.3, (Match.length - y) / vy)
        let height = 0.2 + 2.4 * p * p
        return (vx, vy, (height - h + 0.5 * weight * over * over) / over, height)
    }

    /// Le tir au basket : une cloche. La force choisit la distance à laquelle le ballon redescend à la hauteur de
    /// l'anneau (de 3 à 24 mètres) : il faut la doser pour tomber dedans. `height` est cette distance.
    func lob(_ angle: Double, _ power: Double) -> (vx: Double, vy: Double, vh: Double, height: Double) {
        // (Au basket on tire dans tous les sens : le panier peut être de côté, ou derrière quand on est dans le public.)
        let a = angle, p = max(0, min(1, power))
        let reach = 3.0 + 21.0 * p
        // Plus le tir est long, plus la cloche dure (et monte). La frappe de feu est plus tendue.
        let time = (0.8 + 0.022 * reach) * (gauge >= 1 ? 0.7 : 1 - 0.1 * gauge)
        let speed = reach / time
        return (sin(a) * speed, cos(a) * speed, (Match.hoopHigh - h + 0.5 * weight * time * time) / time, reach)
    }

    /// Les bords de la salle de basket : pas de sortie aux lignes. Derrière chaque ligne, un panneau, puis les gradins
    /// qui montent. Le public renvoie le ballon qui lui arrive ; mais un ballon claqué trop fort traverse les gradins,
    /// et la partie est finie. Derrière soi (là où la caméra ne regarde pas), le ballon est toujours renvoyé.
    private mutating func arena() {
        if y < -Match.boards {
            y = -Match.boards
            vy = max(8.0, abs(vy) * 0.6)
            vx *= 0.8
            shotLeft = 0
            events.append(.crowd)
            return
        }
        // À quelle profondeur le ballon est passé derrière une ligne, et sa vitesse vers l'extérieur de la salle.
        let sideDeep = abs(x) - Match.width / 2, endDeep = y - Match.length
        let deep = max(sideDeep, endDeep)
        guard deep > Match.boards else { return }
        let alongX = sideDeep >= endDeep
        let outward = alongX ? (x > 0 ? vx : -vx) : vy
        // Le panneau et le muret des gradins : un ballon bas rebondit dessus.
        if h < Match.boardHigh, deep < Match.boards + 0.8 {
            if outward > 0 {
                if alongX {
                    x = (x > 0 ? 1 : -1) * (Match.width / 2 + Match.boards)
                    vx = (x > 0 ? -1 : 1) * abs(vx) * 0.55
                    vy *= 0.8
                } else {
                    y = Match.length + Match.boards
                    vy = -abs(vy) * 0.55
                    vx *= 0.8
                }
                events.append(.post)
            }
            return
        }
        // Les gradins montent vers le fond. Le ballon qui y retombe (ou qui arrive tout en haut) est renvoyé par le
        // public, vers le terrain, sauf s'il arrive trop vite : une claque trop forte, et il traverse. Un tir manqué,
        // lui, revient toujours.
        let seat = Match.boardHigh + Match.rise * (deep - Match.boards)
        if (h <= seat && vh <= 0) || deep > Match.boards + Match.terraces {
            if outward > Match.smash, shotLeft <= 0 {
                state = .over
                events.append(.out)
                return
            }
            h = max(h, seat)
            vh = 6.5
            let push = max(8.0, abs(outward) * 0.6)
            if alongX {
                vx = (x > 0 ? -1 : 1) * push
                vy *= 0.6
            } else {
                vy = -push
                vx *= 0.6
            }
            shotLeft = 0
            events.append(.crowd)
        }
    }

    /// Le panier : le ballon qui redescend à travers l'anneau marque ; la planche le renvoie. Rend vrai si c'est marqué.
    private mutating func basket() -> Bool {
        // La planche : un mur au-dessus de l'anneau.
        if vy > 0, h > Match.boardLow, h < Match.boardTop, abs(x) < Match.boardHalf,
           y > Match.boardY - Match.ball, y < Match.boardY + 0.6 {
            y = Match.boardY - Match.ball
            vy = -vy * 0.5
            vx *= 0.8
            postLeft = 1.2
            events.append(.post)
        }
        // L'anneau : le ballon le traverse en descendant.
        let inside = hypot(x, y - Match.hoopY) < Match.ring
        // Monté à travers l'anneau par en dessous (un saut sous le panier) : ça ne compte pas quand il retombe.
        if vh > 0, h >= Match.hoopHigh, h - vh * Match.dt < Match.hoopHigh, inside { below = true }
        if h < 1.0 { below = false }
        guard vh < 0, h <= Match.hoopHigh, h - vh * Match.dt > Match.hoopHigh, inside else { return false }
        if below {
            below = false
            return false
        }
        let scale = 1 + 0.25 * Double(goals)
        score(.goal, scale)
        tally += shotLeft > 0 && shotFar > Match.arc ? 3 : 2
        if shotLeft > 0, shotFar > Match.arc { score(.three, scale) }
        if shotLeft <= 0 { score(.dunk, scale) }
        if shotLeft > 0, shotAir { score(.volley, scale) }
        if shotLeft > 0, blaze { score(.fire, scale) }
        if shotLeft > 0, bent > 5 { score(.curl, scale) }
        if since < 3 { score(.flash, scale) }
        if postLeft > 0 { score(.post, scale) }
        goals += 1
        since = 0
        // Le jeu ne s'arrête pas : le ballon tombe du filet sous le panier, et l'équipe, renforcée, repart à l'assaut.
        // Pas de nouveau tir avant d'être ressorti de la ligne à trois points (ou d'avoir été claqué).
        x *= 0.3
        y = Match.hoopY
        vx = 0
        vy = 0
        shotLeft = 0
        armed = false
        aimRest = 1.5
        blaze = false
        spin = 0
        events.append(.goal)
        return false
    }

    private mutating func shoot(_ angle: Double, _ power: Double) {
        let flight = strike(angle, power)
        shotFar = hypot(x, y - Match.hoopY)
        vx = flight.vx
        vy = flight.vy
        vh = flight.vh
        h = max(h, 0.03)
        state = .play
        shotLeft = 2.0
        shotAir = h > 0.5
        aimRest = 1.0
        shotPower = max(0, min(1, power))
        swipeY = y
        armed = false
        spin = 0
        bent = 0
        blaze = gauge >= 1
        events.append(.shot)
        if blaze {
            gauge = 0
            events.append(.blaze)
        }
    }

    /// Le ballon vient d'être frappé par un adversaire : il file vers la sortie.
    private mutating func struck() {
        h = max(h, 0.03)
        kicks += 1
        peril = 1.7
        edge = false
        // Plus le niveau monte, plus un contact sonne le ballon longtemps : aux premiers niveaux on se rattrape,
        // plus tard un dégagement mène presque toujours en touche.
        stun = min(0.95, 0.35 + 0.05 * Double(tier))
        spin = 0
        blaze = false
        // Renvoyé en l'air dans la surface, il peut être repris de volée (sauf juste après une relance du gardien).
        if aimRest <= 0 { armed = true }
        // Au basket, la claque offre un tir, mais pas tout de suite : le temps que le ballon s'envole vers le public.
        if sport == .basket {
            armed = true
            aimRest = max(aimRest, 0.9)
        }
        combo = 0
        comboLeft = 0
    }

    /// Un joueur de l'équipe.
    private mutating func player(_ i: Int, _ s: inout ActorState, live: Bool, chasing: [Int], wave: Wave) {
        var dx = x - s.x, dy = y - s.y
        var dist = hypot(dx, dy)
        // Le colosse : plus large, plus haut (on ne lui passe presque plus au-dessus), un peu plus lent, et il ne tacle pas.
        let giant = i == Match.giantAt && has(.giant)
        let body = giant ? Match.giantBody : Match.body, head = giant ? Match.giantHead : Match.head
        if s.mode == 1 {
            // Le tacle : il glisse tout droit en ralentissant. À terre, donc sautable.
            let slow = exp(-2.4 * Match.dt)
            s.vx *= slow
            s.vy *= slow
            s.x += s.vx * Match.dt
            s.y += s.vy * Match.dt
            s.timer -= Match.dt
            if s.closest >= 0, dist < s.closest { s.closest = dist }
            if live, !held, blaze, dist < body + Match.ball + 0.1, h < head {
                // Une frappe de feu ne s'arrête pas : elle l'envoie au tapis.
                s.mode = 2
                s.timer = 1.6
                s.vx = 0
                s.vy = 0
                s.closest = -1
                s.brushed = false
                events.append(.knock)
                return
            }
            if live, !held, s.closest >= 0, dist < body + Match.ball + 0.1 {
                if h < Match.low {
                    // Il emporte le ballon dans le sens de la glissade.
                    vx = s.fx * 6.5
                    vy = s.fy * 6.5 - 1.5
                    vh = 4.0
                    struck()
                    s.cool = 1.0
                    s.closest = -1
                    events.append(.tackle)
                } else {
                    s.brushed = true
                }
            }
            if s.timer <= 0 {
                if live, s.closest >= 0 {
                    if s.brushed {
                        score(.leap)
                    } else if s.closest < Match.near {
                        score(.dodge)
                    }
                }
                s.mode = 2
                s.timer = wave.down
                s.vx = 0
                s.vy = 0
                s.brushed = false
            }
            return
        }
        if s.mode == 2 {
            s.timer -= Match.dt
            if s.timer <= 0 {
                s.mode = 0
                s.cool = max(s.cool, 0.25)
            }
            return
        }
        // Debout : il presse le ballon ou revient à son poste (qui suit un peu le ballon).
        // Chacun a son caractère : son poste suit le ballon plus ou moins, avec son propre temps de retard, il piétine
        // à son rythme, court un peu plus ou un peu moins vite et arrive par son côté.
        // Ceux du mur restent en ligne : leur poste ne suit presque pas le ballon en long.
        let walled = has(.wall) && i < 5
        let spot = versus ? Match.versusSpots[i] : Match.spot(i, wall: walled)
        let quirk = Match.quirks[i]
        let follow = min(1, quirk.react * Match.dt)
        // (En match, leurs deux attaquants restent dans notre camp.)
        let slideY = versus && i < 2 ? quirk.slideY * 0.3 : quirk.slideY
        s.ax += (spot.x + x * quirk.slideX - s.ax) * follow
        s.ay += (max(8.0, min(Match.length - 6.0, spot.y + (y - Match.length / 2) * (walled ? 0.1 : slideY))) - s.ay) * follow
        let hx = s.ax + cos(t * quirk.beat + quirk.phase) * quirk.roam
        let hy = s.ay + sin(t * quirk.beat * 0.8 + quirk.phase) * quirk.roam
        // (En match, leurs deux attaquants attendent tant que le ballon est au-delà de leur ligne.)
        let waits = versus && i < 2 && y > Match.frontLine
        let wants = live && s.cool <= 0.4 && !waits && (chasing.contains(i) || hypot(x - hx, y - hy) < wave.zone)
        var speed = wave.pace * quirk.pace * (giant ? Match.giantPace : 1)
        var tx = hx, ty = hy
        if versus, lofted, i < 2, live, s.cool <= 0.4 {
            // Un long ballon est en l'air : leurs attaquants courent là où il retombera.
            tx = landX
            ty = landY
        } else if wants {
            tx = x + vx * wave.lead * quirk.lead
            ty = y + vy * wave.lead * quirk.lead
            // De loin, il vient par son côté ; de près, droit sur le ballon.
            if dist > 3 { tx += quirk.flank }
            // Le dernier des presseurs coupe la route vers l'arrière au lieu de courir dans le dos du ballon.
            if chasing.count > 1, chasing.last == i { ty -= 2.5 }
        } else {
            speed *= 0.7
        }
        let gx = tx - s.x, gy = ty - s.y
        let gap = hypot(gx, gy)
        var wx = 0.0, wy = 0.0
        if gap > 0.15 {
            wx = gx / gap * speed
            wy = gy / gap * speed
        }
        var ax = wx - s.vx, ay = wy - s.vy
        let need = hypot(ax, ay)
        let most = (has(.rain) ? Match.wetTurn : Match.turn) * Match.dt
        if need > most {
            ax *= most / need
            ay *= most / need
        }
        s.vx += ax
        s.vy += ay
        s.x += s.vx * Match.dt
        s.y += s.vy * Match.dt
        let run = hypot(s.vx, s.vy)
        if run > 0.3 {
            s.fx = s.vx / run
            s.fy = s.vy / run
        }
        if !live || held { return }
        dx = x - s.x
        dy = y - s.y
        dist = hypot(dx, dy)
        if s.cool > 0 {
            s.brushed = false
            return
        }
        if blaze, dist < body + Match.ball, h < head {
            // Une frappe de feu ne se dégage pas : elle renverse celui qui s'y frotte.
            s.mode = 2
            s.timer = 1.6
            s.vx = 0
            s.vy = 0
            s.brushed = false
            events.append(.knock)
            return
        }
        // Au basket, un tir qui monte ne se contre pas, et une seule claque à la fois.
        if sport == .basket, (shotLeft > 0 && vh > 0) || slap > 0 { return }
        if sport == .basket, dist < body + Match.ball, h < head {
            // La claque : le ballon s'envole vers le public, de plus en plus fort à chaque niveau. Les premières
            // retombent dans les gradins, qui le renvoient ; plus tard, elles l'expédient à travers.
            slap = 0.3
            let side = (abs(x) > 0.5 ? x : dx) >= 0 ? 1.0 : -1.0
            let force = min(34.0, 16.0 + 1.5 * Double(goals))
            vx = side * force * 0.9
            vy = -force * 0.3
            vh = min(16.0, 9.0 + 0.8 * Double(goals))
            struck()
            s.cool = 1.1
            s.brushed = false
            events.append(.kick)
            return
        }
        if versus, dist < body + Match.ball, h < head {
            // En match, il ne dégage pas : il allonge vers notre but, et de près il frappe, du côté que notre gardien
            // laisse ouvert, à une hauteur qui change d'une fois à l'autre.
            if hypot(x, y) < Match.shootFrom + Match.shootMore * Double(rank) {
                let g = mates[Match.guardAt].x
                let side = abs(g) > 0.3 ? (g >= 0 ? -1.0 : 1.0) : (kicks % 2 == 0 ? 1.0 : -1.0)
                let gx = side * (Match.goal - Match.strikeIns[kicks % Match.strikeIns.count]) - x, gy = -y
                var gap = hypot(gx, gy)
                if gap == 0 { gap = 1 }
                let speed = min(Match.strikeMost, Match.strikePace + Match.strikeMore * Double(rank))
                // (Tout près de sa cible, la frappe ne part pas à la verticale : elle met au moins un instant.)
                let time = max(0.15, gap / speed)
                vx = gx / gap * speed
                vy = gy / gap * speed
                let high = min(Match.strikeTop, 0.5 + 0.35 * Double(kicks % 5) + Match.strikeHigh * Double(rank))
                vh = (high - h + 0.5 * Match.gravity * time * time) / time
                struck()
                stun = max(stun, time)
                lofted = false
                events.append(.strike)
            } else {
                struck()
                longBall()
                events.append(.kick)
            }
            peril = 0
            s.cool = 1.1
            s.brushed = false
            return
        }
        if dist < body + Match.ball, h < head {
            // Le dégagement : vers la ligne de touche la plus proche, en cloche, et juste assez fort pour sortir
            // si le ballon ne freine pas de lui-même.
            let side = (abs(x) > 0.5 ? x : dx) >= 0 ? 1.0 : -1.0
            let force = max(Match.kick, min(26.0, (Match.width / 2 - abs(x) + 4.0) / 1.2))
            vx = side * force * 0.88
            vy = -force * 0.48
            vh = 5.5
            struck()
            s.cool = 1.1
            s.brushed = false
            events.append(.kick)
            return
        }
        // Le crochet : il était tout près du ballon, et le ballon lui a échappé.
        if dist < 1.45 {
            s.brushed = true
        } else if s.brushed, dist > 2.3 {
            s.brushed = false
            score(.feint)
        }
        // Le tacle glissé : à bonne distance, ballon au sol, il se jette vers l'endroit où le ballon sera.
        if wants, wave.slides, !giant, h < 0.3, dist > 1.8, dist < wave.reach {
            let px = x + vx * 0.22 - s.x, py = y + vy * 0.22 - s.y
            let far = max(1e-6, hypot(px, py))
            s.fx = px / far
            s.fy = py / far
            s.vx = s.fx * Match.lunge
            s.vy = s.fy * Match.lunge
            s.mode = 1
            s.timer = 0.5
            s.closest = dist
            s.brushed = false
            events.append(.slide)
        }
    }

    /// Le ballon rebondit sur un rond immobile (un poteau). Rend vrai si le choc était franc.
    private mutating func bounce(_ cx: Double, _ cy: Double, _ radius: Double, _ spring: Double) -> Bool {
        let dx = x - cx, dy = y - cy
        let reach = radius + Match.ball
        let d2 = dx * dx + dy * dy
        if d2 >= reach * reach || d2 < 1e-9 { return false }
        let dist = d2.squareRoot()
        let nx = dx / dist, ny = dy / dist
        x = cx + nx * reach
        y = cy + ny * reach
        let into = vx * nx + vy * ny
        if into < 0 {
            vx -= (1 + spring) * into * nx
            vy -= (1 + spring) * into * ny
            return into < -1.5
        }
        return false
    }

    /// Le gardien : il suit le ballon sur sa ligne, plonge, attrape et relance.
    private mutating func keeper(_ s: inout ActorState, live: Bool, pace: Double) {
        let line = Match.length - 0.9
        let span = Match.goal - 0.5
        s.y = line
        if s.mode == 3 {
            x = s.x
            y = line - 0.5
            h = 0.9
            vx = 0; vy = 0; vh = 0
            s.timer -= Match.dt
            if s.timer <= 0 {
                // La relance : loin devant, vers le milieu, d'un côté puis de l'autre.
                let side = throwCount % 2 == 0 ? 1.0 : -1.0
                throwCount += 1
                held = false
                // Une relance n'offre pas de frappe : il faut ressortir de la surface et y revenir.
                armed = false
                aimRest = 2.5
                vx = side * 2.0 - s.x * 0.5
                vy = -10.5
                vh = 6.5
                // En match il dégage loin, vers ses attaquants.
                if versus { longBall() }
                s.mode = 0
                s.cool = 1.2
                events.append(.thrown)
            }
            return
        }
        if s.mode == 1 {
            if versus {
                // En match il plonge vers l'endroit où le ballon arrive, et pas plus loin.
                let gap = max(-span, min(span, s.ax)) - s.x
                let move = min(abs(gap), min(Match.versusLeapMost, Match.versusLeap + Match.versusLeapMore * Double(rank)) * Match.dt)
                s.x += gap > 0 ? move : -move
            } else {
                s.x = max(-span, min(span, s.x + s.fx * pace * 2.2 * Match.dt))
            }
            s.timer -= Match.dt
            if s.timer <= 0 {
                s.mode = 2
                s.timer = 1.0
            }
        } else if s.mode == 2 {
            s.timer -= Match.dt
            if s.timer <= 0 { s.mode = 0 }
        } else {
            let close = live && y > Match.length - 18
            var aim = close ? max(-span, min(span, x + vx * 0.25)) : 0.0
            // (En match il ne suit pas le ballon jusqu'au poteau : il reste entre le ballon et le milieu de son but.)
            if versus { aim = max(-1.6, min(1.6, aim * 0.2)) }
            let gap = aim - s.x
            if abs(gap) > 0.02 {
                let move = min(abs(gap), pace * Match.dt)
                s.x += gap > 0 ? move : -move
            }
            // Le plongeon : le ballon arrive vite et il est trop loin pour être rejoint en marchant.
            if close, s.cool <= 0, vy > 3, line - y < max(3.5, vy * 0.3), y < line {
                let landing = x + vx * (line - y) / vy
                if abs(landing - s.x) > 0.9, abs(landing) < Match.goal + 0.5 {
                    s.mode = 1
                    // (En match, son plongeon dure jusqu'à l'arrivée du ballon.)
                    s.timer = versus ? 0.45 : 0.28
                    s.fx = landing > s.x ? 1 : -1
                    s.ax = landing
                    events.append(.dive)
                }
            }
        }
        // L'arrêt : debout il attrape jusqu'au-dessus de sa tête, en plongeant moins haut, à terre seulement les ballons au sol.
        // (Au basket, un tir qui monte ne se contre pas.)
        if sport == .basket, shotLeft > 0, vh > 0 { return }
        if !held, live, s.cool <= 0, h < (s.mode == 0 ? 2.6 : (s.mode == 1 ? (versus ? Match.versusDive : 1.5) : Match.low)) {
            let dx = x - s.x, dy = y - line
            let reach = Match.keeperBody + Match.ball + (s.mode == 1 ? 0.25 : 0)
            if dx * dx + dy * dy < reach * reach, blaze {
                // Une frappe de feu traverse ses gants : il est renversé, le ballon continue.
                s.mode = 2
                s.timer = 1.2
                s.cool = 1.2
                events.append(.knock)
            } else if dx * dx + dy * dy < reach * reach {
                held = true
                s.mode = 3
                s.timer = 0.55
                peril = 0
                events.append(.caught)
            }
        }
    }
}

// MARK: - Le robot

/// Un joueur automatique : il sert aux captures d'écran et à la partie qu'on voit tourner derrière l'accueil.
/// Il essaie chaque plan (une courte suite de gestes) sur une copie de la partie et joue le meilleur,
/// comme le robot de tools/sim.py.
struct Bot {
    private typealias Plan = [(wait: Int, action: Match.Action)]

    private static let directions: [(dx: Double, dy: Double)] = (0..<16).map { k in
        (sin(Double(k) * Double.pi / 8), cos(Double(k) * Double.pi / 8))
    }
    private static let ahead: [(dx: Double, dy: Double)] = [0, 1, 15, 2, 14].map { directions[$0] }

    private static let plans: [Plan] = {
        var all: [Plan] = [[], [(0, .jump)]]
        for d in directions {
            for power in [0.25, 1.0] { all.append([(0, .swipe(dx: d.dx, dy: d.dy, power: power))]) }
        }
        // Un élan puis un saut : pour passer par-dessus un tacle ou un gardien à terre.
        for d in ahead {
            for wait in [6, 16, 28] { all.append([(0, .swipe(dx: d.dx, dy: d.dy, power: 1)), (wait, .jump)]) }
        }
        return all
    }()

    /// Moins il est vif, plus il laisse d'images entre deux décisions.
    let every: Int
    let horizon: Int
    private var frame = 0
    private var queue: [Int: Match.Action] = [:]
    private var aimed = 0

    init(every: Int = 15, horizon: Int = 70) {
        self.every = every
        self.horizon = horizon
    }

    private func worth(_ match: Match, _ plan: Plan) -> Double {
        var trial = match
        trial.events = []
        let before = trial.kicks
        for i in 0..<horizon {
            trial.step(plan.first { $0.wait == i }?.action)
            trial.events.removeAll(keepingCapacity: true)
            // (En match : encaisser un but, c'est le pire.)
            if trial.against > match.against { return -2500 + Double(i) }
            if trial.net { return 2000 - Double(i) }
            // Arriver dans la surface avec une frappe à armer : presque aussi bien qu'un but.
            if trial.state == .aim { return 1500 - Double(i) }
            // (Le coup de sifflet final d'un match : ni bien ni mal.)
            if trial.state == .over, match.versus { break }
            if trial.state == .over { return -3000 + Double(i) }
            if trial.goals > match.goals { return 2000 - Double(i) }
        }
        if match.sport == .basket {
            // Au basket : s'approcher du panier quand le tir est disponible, sinon ressortir de la ligne à trois
            // points ; et rester sur le parquet.
            let far = hypot(trial.x, trial.y - Match.hoopY)
            var score = trial.armed ? -far : min(far, Match.arc + 3) - 40
            score -= 30 * Double(trial.kicks - before)
            if trial.held { score -= 30 }
            score -= 2 * max(0, abs(trial.x) - (Match.width / 2 - 3))
            score -= 2 * max(0, trial.y - (Match.length - 2)) + 2 * max(0, 2 - trial.y)
            return score
        }
        var score = trial.y + 0.2 * max(-6, min(10, trial.vy))
        score -= 30 * Double(trial.kicks - before)
        if trial.held { score -= 30 }
        // Loin des lignes de touche, et face au but quand on s'en approche.
        score -= 1.2 * max(0, abs(trial.x) - (Match.width / 2 - 3))
        // À côté du but, près de la ligne de fond : il n'y a rien à gagner et tout à perdre.
        if trial.y > Match.length - 3, abs(trial.x) > Match.goal { score -= 25 }
        if trial.y > Match.length - 14 { score -= 0.6 * max(0, abs(trial.x) - (Match.goal - 1)) }
        return score
    }

    /// Le geste à faire à cette image (à appeler une fois par pas de la partie).
    mutating func action(for match: Match) -> Match.Action? {
        defer { frame += 1 }
        if match.state == .aim {
            // Sa frappe : le côté opposé au gardien, assez fort pour monter.
            queue = [:]
            aimed += 1
            guard aimed > 20 else { return nil }
            aimed = 0
            if match.sport == .basket {
                // Au basket : droit sur le panier, dosé pour retomber dedans.
                let far = hypot(match.x, Match.hoopY - match.y)
                return .shoot(angle: atan2(-match.x, Match.hoopY - match.y), power: (far - 3) / 21)
            }
            let target = match.st[Match.keeperAt].x >= 0 ? -(Match.goal - 0.9) : Match.goal - 0.9
            return .shoot(angle: atan2(target - match.x, Match.length - match.y), power: 0.8)
        }
        // (Au basket, il laisse voler son tir.)
        if match.state == .goal || match.state == .over || (match.sport == .basket && match.shotLeft > 0 && match.h > 0.5) {
            queue = [:]
            return nil
        }
        if frame % every == 0, !match.held, queue.isEmpty {
            var best: Plan = []
            var value = -Double.infinity
            for plan in Bot.plans {
                var v = worth(match, plan)
                if plan.isEmpty { v += 0.15 }
                if v > value {
                    best = plan
                    value = v
                }
            }
            for item in best { queue[frame + item.wait] = item.action }
        }
        if let action = queue.removeValue(forKey: frame) { return action }
        if match.state == .ready, queue.isEmpty { return .swipe(dx: 0, dy: 1, power: 0.6) }
        return nil
    }
}
