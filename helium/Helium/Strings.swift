import Foundation

// Les textes : écrits en français dans le code, `L` donne l'anglais quand l'iPhone n'est pas en français.
// tools/textes.py vérifie que chaque texte du code est dans la table.

enum Lang: String {
    case fr, en
    static var current: Lang = {
        let code = Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? "fr"
        return code.hasPrefix("fr") ? .fr : .en
    }()
    /// La langue de l'app avec les habitudes de la région (12 ou 24 heures, virgule ou point).
    static var locale: Locale {
        let here = Locale.current
        if here.language.languageCode?.identifier == current.rawValue { return here }
        return Locale(identifier: current == .fr ? "fr_FR" : "en_US")
    }
}

func L(_ fr: String) -> String { Lang.current == .fr ? fr : (ENGLISH[fr] ?? fr) }
func LF(_ fr: String, _ args: CVarArg...) -> String { String(format: L(fr), arguments: args) }

let ENGLISH: [String: String] = [
    // Formes, couleurs, moments
    "Comprimé": "Tablet", "Comprimé long": "Caplet", "Gélule": "Capsule", "Capsule molle": "Softgel", "Carré": "Square", "Gouttes": "Drops",
    "Jaune": "Yellow", "Ambre": "Amber", "Rouge": "Red", "Rose": "Pink", "Violet": "Purple", "Bleu": "Blue", "Turquoise": "Teal",
    "Vert": "Green", "Brun": "Brown", "Blanc": "White", "Gris": "Grey",
    "Sans précision": "Any time", "au réveil": "on waking", "avant le petit-déjeuner": "before breakfast", "avec le petit-déjeuner": "with breakfast",
    "avant le déjeuner": "before lunch", "avec le déjeuner": "with lunch", "entre les repas": "between meals",
    "avant le dîner": "before dinner", "avec le dîner": "with dinner", "au coucher": "before bed",
    "UI": "IU", "milliards": "billion", "gouttes": "drops",
    "Union européenne": "European Union", "États-Unis": "United States", "Apport du jour": "Daily value",
    // Prises
    "Maintenant": "Now", "Prévue à %@": "Due at %@", "Prise à %@": "Taken at %@", "Pas ce jour-là": "Skipped", "au lieu de %@": "moved from %@",
    "Jour": "Day", "Traitement": "Treatment", "Quantité": "Quantity", "Heure prévue": "Planned time", "État": "Status", "Heure de prise": "Time taken",
    "Prise": "Taken", "Sautée": "Skipped", "Non notée": "Not logged",
    // Exemple
    "Vitamine D": "Vitamin D", "Vitamine D3": "Vitamin D3", "Vitamine K2": "Vitamin K2", "Vitamine C": "Vitamin C", "Vitamine B6": "Vitamin B6",
    "Oméga 3": "Omega 3", "Fer": "Iron", "Probiotique": "Probiotic", "Magnésium": "Magnesium",
    "Prescrite pour l’hiver": "Prescribed for winter", "Une au déjeuner, une au dîner": "One at lunch, one at dinner", "Cure de trois mois": "For three months",
    "Deux mois, puis pause": "Two months, then a break", "Le soir, avec un verre d’eau": "In the evening, with water",
    // Accueil
    "Tout est pris": "All taken", "%d à prendre": "%d left today", "Dès %@": "From %@", "Rien ce jour-là": "Nothing planned", "Rien aujourd’hui": "Nothing today",
    "%@ demain, %@": "%@ tomorrow, %@", "%@ %@, %@": "%@ on %@, %@", "Aucune autre prise prévue": "Nothing else planned", "Demain": "Tomorrow",
    "Maintenez la pilule pour la prendre": "Press and hold the pill to take it", "Prendre": "Take now",
    "Pas aujourd’hui": "Skip today", "4 heures plus tard": "4 hours later", "1 heure plus tard": "1 hour later", "30 minutes plus tard": "30 minutes later",
    "Reporter": "Later", "Annuler": "Undo", "Fermer": "Close", "La journée et la semaine": "Day and week", "Voir la composition": "See what’s inside",
    "Glissez vers le haut pour voir demain": "Swipe up to see tomorrow", "Un sachet par jour": "One pouch a day",
    "Ajoutez ce que vous prenez : chaque prise tombera ici, à son heure.": "Add what you take: each dose will drop in here, on time.",
    "Ajouter un traitement": "Add a treatment", "Essayer avec un exemple": "Try with an example",
    "Hélium est un aide-mémoire. Il ne donne pas de conseil médical.": "Hélium is a memory aid. It gives no medical advice.",
    "Composition non renseignée": "No composition yet", "Recopiez l’étiquette pour voir ce qu’il y a dedans.": "Copy the label to see what’s inside.",
    "Ajouter la composition": "Add the composition", "Prise suivante : %@": "Next dose: %@", "Reste %d": "%d left",
    // Journée
    "Aujourd’hui": "Today", "Traitements": "Treatments", "Réglages": "Settings", "Sauter cette prise": "Skip this dose", "Remettre cette prise": "Restore this dose",
    "Rien à prendre ce jour-là.": "Nothing to take that day.", "Bientôt à court": "Running low", "%@ : il en reste %d": "%@: %d left",
    "Noter comme prise": "Mark as taken", "Noter comme non prise": "Mark as not taken", "%d sur %d": "%d of %d",
    // Traitements
    "Aucun traitement pour l’instant.": "No treatments yet.", "Tous les jours": "Every day", "Certains jours": "Some days", "Tous les X jours": "Every X days",
    "Tous les %d jours": "Every %d days", "%d fois par jour": "%d times a day", "Terminé": "Finished", "Jusqu’au %@": "Until %@",
    // Fiche d'un traitement
    "Nouveau traitement": "New treatment", "Modifier": "Edit", "Enregistrer": "Save", "Abandonner": "Cancel", "Nom du traitement": "Treatment name",
    "Note, par exemple « prescrit en mars »": "Note, e.g. “prescribed in March”", "Forme": "Shape", "Couleur": "Colour", "Couleur du corps": "Body colour", "Couleur du bouchon": "Cap colour",
    "Heures de prise": "Times", "Ajouter une heure": "Add a time", "Retirer cette heure": "Remove this time", "Quantité : %d": "Quantity: %d", "Moment": "Moment",
    "Rythme": "Schedule", "Début": "Starts", "Date de fin": "End date", "Fin": "Ends",
    "Composition": "Composition", "Ajouter un composant": "Add a component", "Composant": "Component", "Unité": "Unit", "Retirer": "Remove",
    "Recopiez les quantités de l’étiquette, pour une unité. Quatre composants au plus.": "Copy the amounts from the label, for one unit. Four components at most.",
    "Stock": "Stock", "Suivre le stock": "Track the stock", "Il en reste": "Left in the box", "Prévenir à": "Warn me at",
    "Rappels": "Reminders", "Me rappeler chaque prise": "Remind me of each dose", "Retirer ce traitement": "Remove this treatment",
    "Retirer %@ ?": "Remove %@?", "Les prises déjà notées restent dans l’historique.": "Doses already logged stay in the history.",
    "Garder": "Keep", "Suivez votre ordonnance et la notice : Hélium ne vérifie ni les doses ni les interactions.": "Follow your prescription and the leaflet: Hélium checks neither doses nor interactions.",
    // Réglages
    "Rappels à l’heure des prises": "Reminders at dose times", "Masquer les noms dans les rappels": "Hide names in reminders",
    "Les notifications sont coupées pour Hélium.": "Notifications are off for Hélium.", "Ouvrir les réglages de l’iPhone": "Open iPhone Settings",
    "Sons": "Sounds", "Apports de référence": "Reference intakes", "Étiquetage": "Labelling",
    "À propos des apports de référence": "About the reference intakes",
    "Le pourcentage est la quantité que vous avez saisie, divisée par la valeur de référence des étiquettes : règlement (UE) n° 1169/2011, annexe XIII, ou Daily Values de la FDA (21 CFR 101.9). C’est un repère d’étiquetage pour un adulte, pas une dose conseillée.":
        "The percentage is the amount you typed divided by the reference value used on labels: Regulation (EU) No 1169/2011, Annex XIII, or FDA Daily Values (21 CFR 101.9). It is a labelling reference for an adult, not a recommended dose.",
    "Données": "Data", "Partager l’historique": "Share the history", "Les 90 derniers jours, dans un tableau.": "The last 90 days, as a table.",
    "Charger l’exemple": "Load the example", "Tout effacer": "Erase everything", "Effacer tous les traitements et tout l’historique ?": "Erase all treatments and history?",
    "Remplacer vos traitements par l’exemple ?": "Replace your treatments with the example?", "Remplacer": "Replace",
    "Cette action ne peut pas être annulée.": "This can’t be undone.",
    "Hélium est un aide-mémoire. L’app ne donne pas de conseil médical et ne remplace ni votre médecin ni votre pharmacien. Vos données restent sur cet iPhone.":
        "Hélium is a memory aid. It gives no medical advice and does not replace your doctor or pharmacist. Your data stays on this iPhone.",
    "Confidentialité": "Privacy", "Assistance": "Support", "Version %@": "Version %@", "OK": "OK",
    // Rappels
    "C’est l’heure de votre prise": "Time for your dose", "Pris": "Taken", "Plus tard": "Later",
    "Vos prochains rappels": "Your next reminders", "Ouvrez Hélium pour programmer la suite de vos rappels.": "Open Hélium to schedule the rest of your reminders.",
    "Un traitement arrive au bout de sa boîte": "One of your boxes is running out",
]
