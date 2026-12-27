import Foundation

// Les textes de l'appli. Ils sont écrits en français dans le code ; `L` donne leur version anglaise quand
// l'appareil n'est pas réglé en français.

private let ENGLISH: [String: String] = [
    // Accueil
    "Filme-toi, fais le geste : la technique surgit à l’écran, avec le son.": "Film yourself, make the move: the technique bursts onto the screen, with sound.",
    "Lancer la caméra": "Start the camera",
    "Voir la démo en grand": "Watch the full demo",
    "Tout se passe sur ton appareil. Aucune image n’est envoyée ni conservée.": "Everything happens on your device. No image is sent or kept.",
    "Quinze techniques, gestes et mudras": "Fifteen techniques, moves and mudras",
    "Couleur d’énergie": "Energy colour",
    "Selon la technique": "By technique",
    "Azur": "Azure", "Jade": "Jade", "Violet": "Violet", "Rose": "Pink", "Or": "Gold", "Braise": "Ember",
    "Afficher le suivi des mains": "Show hand tracking",
    // En jeu
    "Accueil": "Home", "Son": "Sound", "Son coupé": "Sound off", "Changer de caméra": "Flip camera",
    "Techniques": "Techniques", "Photo": "Photo", "Filmer": "Record", "Arrêter": "Stop", "Fermer": "Close",
    "Caméra active": "Camera on",
    "Montre tes mains à la caméra": "Show your hands to the camera",
    "Ouverture de la caméra…": "Opening the camera…",
    "La caméra est en pause.": "The camera is paused.",
    "Photo enregistrée dans Photos": "Photo saved to Photos",
    "Vidéo enregistrée dans Photos": "Video saved to Photos",
    "L’enregistrement a échoué.": "Saving failed.",
    "Autorise l’ajout à Photos dans Réglages pour garder tes images.": "Allow adding to Photos in Settings to keep your pictures.",
    "La caméra n’est pas autorisée. Ouvre Réglages, puis Kiai, et active Caméra.": "The camera is not allowed. Open Settings, then Kiai, and turn Camera on.",
    "Aucune caméra trouvée sur cet appareil. La démo montre toutes les techniques.": "No camera found on this device. The demo shows every technique.",
    "La caméra n’a pas démarré. Ferme les autres applis qui l’utilisent, puis relance.": "The camera did not start. Close other apps using it, then try again.",
    "Ouvrir les réglages": "Open Settings",
    "Pose le téléphone à demi ouvert : tu as les deux mains libres.": "Stand the phone half open: both hands are free.",
    "Voir ce geste dans la démo": "See this move in the demo",
    "Image filmée avec les effets des techniques": "Filmed picture with the technique effects",
    // Techniques
    "VAGUE D'ÉNERGIE": "ENERGY WAVE", "ORBE TOURBILLON": "VORTEX ORB", "FUSION VIOLETTE": "VIOLET FUSION",
    "POING FOUDRE": "THUNDER FIST", "RAYON PERÇANT": "PIERCING RAY", "AURA ARDENTE": "BLAZING AURA",
    "ASTRE GÉANT": "GIANT STAR", "SOUFFLE DU DRAGON": "DRAGON BREATH", "BOUCLIER PRISME": "PRISM SHIELD",
    "CROISSANT TRANCHANT": "CRESCENT SLASH", "AILES CÉLESTES": "CELESTIAL WINGS", "NUIT ASTRALE": "ASTRAL NIGHT",
    "PLAINE DE BRAISES": "EMBER PLAIN", "ABYSSE AZUR": "AZURE ABYSS", "DÉDOUBLEMENT": "MIRROR DOUBLES",
    "Rapproche tes deux mains pour charger, puis pousse d’un coup sec.": "Bring both hands together to charge, then push sharply.",
    "Ouvre une main, doigts tendus. Un geste vif lance l’orbe.": "Open one hand, fingers straight. A quick flick throws the orb.",
    "Un orbe dans chaque main : un bleu, un rouge. Rapproche-les, ils fusionnent. Puis pousse.": "An orb in each hand: one blue, one red. Bring them together and they fuse. Then push.",
    "Serre le poing. Frappe vers la caméra pour l’onde de choc.": "Clench your fist. Punch toward the camera for the shockwave.",
    "Tends l’index seul : le rayon suit ton doigt.": "Point your index finger alone: the ray follows it.",
    "Serre les deux poings, bras écartés, et tiens la pose.": "Clench both fists, arms apart, and hold the pose.",
    "Lève les deux mains ouvertes au-dessus de la tête, puis abats-les.": "Raise both open hands above your head, then bring them down.",
    "Porte ton poing devant la bouche : les flammes partent du côté de ta main.": "Hold your fist in front of your mouth: the flames shoot out on your hand's side.",
    "Croise les avant-bras devant toi et tiens la garde.": "Cross your forearms in front of you and hold the guard.",
    "Tends l’index et le majeur : une lame apparaît. Un coup sec lance le croissant.": "Hold out your index and middle fingers: a blade appears. A sharp swing throws the crescent.",
    "Écarte grand les bras, mains ouvertes, et tiens la pose.": "Spread your arms wide, hands open, and hold the pose.",
    "Territoire. Mudra à une main : index et majeur dressés devant la poitrine, sans bouger. Le décor devient un ciel étoilé.": "Territory. One-hand mudra: index and middle fingers raised in front of your chest, held still. The room becomes a starry sky.",
    "Territoire. Mudra : mains jointes, les deux index dressés. Une terre de lave s’ouvre autour de toi.": "Territory. Mudra: hands clasped, both index fingers raised. A land of lava opens around you.",
    "Territoire. Mudra : paumes jointes devant la poitrine, doigts vers le haut. Tu plonges dans les profondeurs.": "Territory. Mudra: palms together in front of your chest, fingers up. You dive into the deep.",
    "Mudra : croise l’index et le majeur d’une main sur ceux de l’autre. Tes doubles apparaissent.": "Mudra: cross the index and middle fingers of one hand over those of the other. Your doubles appear.",
    // Légendes de la démonstration
    "Mains jointes : la charge monte": "Hands together: the charge builds",
    "Pousse d’un coup sec": "Push sharply",
    "Main ouverte : l’orbe se forme": "Open hand: the orb forms",
    "Un geste vif le lance": "A quick flick throws it",
    "Poing serré : la foudre crépite": "Clenched fist: lightning crackles",
    "Frappe vers la caméra": "Punch toward the camera",
    "Index tendu : le rayon suit ton doigt": "Index out: the ray follows your finger",
    "Deux poings serrés, bras écartés": "Both fists clenched, arms apart",
    "Mains ouvertes au-dessus de la tête": "Open hands above your head",
    "Abats les bras": "Bring your arms down",
    "Un orbe dans chaque main : un bleu, un rouge": "An orb in each hand: one blue, one red",
    "Rapproche-les : ils fusionnent": "Bring them together: they fuse",
    "Pousse : tout part": "Push: it all goes",
    "Poing devant la bouche : les flammes partent": "Fist at your mouth: the flames shoot out",
    "Avant-bras croisés : le bouclier tient": "Forearms crossed: the shield holds",
    "Index et majeur tendus : la lame apparaît": "Index and middle fingers out: the blade appears",
    "Un coup sec lance le croissant": "A sharp swing throws the crescent",
    "Bras grands ouverts, mains ouvertes": "Arms wide, hands open",
    "Mudra : index et majeur dressés, sans bouger": "Mudra: index and middle fingers raised, held still",
    "Territoire : le décor bascule": "Territory: the room flips",
    "Mudra : mains jointes, index dressés": "Mudra: hands clasped, index fingers raised",
    "Territoire : une plaine de braises": "Territory: a plain of embers",
    "Mudra : paumes jointes, doigts vers le haut": "Mudra: palms together, fingers up",
    "Territoire : les profondeurs": "Territory: the deep",
    "Mudra : deux doigts croisés sur deux doigts": "Mudra: two fingers crossed over two fingers",
    "Tes doubles apparaissent": "Your doubles appear",
]

/// Vrai si l'appli doit parler français. Les captures automatiques peuvent forcer la langue.
var kiaiSpeaksFrench: Bool = {
    let first = (Locale.preferredLanguages.first ?? "fr").lowercased()
    return first.hasPrefix("fr")
}()

func L(_ fr: String) -> String {
    kiaiSpeaksFrench ? fr : (ENGLISH[fr] ?? fr)
}
