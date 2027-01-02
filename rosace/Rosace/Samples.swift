import Foundation

// Un agenda de famille pour découvrir l'appli (et pour les captures) : il se construit autour d'aujourd'hui,
// dans la langue de l'appli. Rien n'est vrai : noms, lieux et liens sont inventés.

enum Samples {

    static func s(_ fr: String, _ en: String, _ ja: String, _ de: String) -> String {
        switch Lang.current {
        case .fr: return fr
        case .en: return en
        case .ja: return ja
        case .de: return de
        }
    }

    /// Trois rendez-vous « toute la journée » de plus, pour montrer un jour chargé (Launch, `+plein`).
    static func busy(_ day: Date, _ tags: [Tag]) -> [Item] {
        let titles = [s("Vacances scolaires", "School holidays", "冬休み", "Schulferien"),
                      s("Papa – télétravail", "Dad – working from home", "パパ 在宅勤務", "Papa – Homeoffice"),
                      s("Maman – salon du livre", "Mom – book fair", "ママ ブックフェア", "Mama – Buchmesse")]
        return titles.enumerated().map { index, title in
            var item = Item(kind: .event, title: title, start: Cal.startOfDay(day), allDay: true)
            if index > 0, index <= tags.count { item.tagIDs = [tags[index - 1].id] }
            return item
        }
    }

    static func make(now: Date) -> (tags: [Tag], items: [Item]) {
        let base = Cal.startOfDay(now)
        let papa = Tag(name: s("Papa", "Dad", "パパ", "Papa"), color: 0)
        let maman = Tag(name: s("Maman", "Mom", "ママ", "Mama"), color: 1)
        let lea = Tag(name: s("Léa", "Lily", "ゆい", "Lena"), color: 0)
        let hugo = Tag(name: s("Hugo", "Noah", "そうた", "Ben"), color: 0)
        var items: [Item] = []

        func at(_ day: Int, _ h: Int, _ m: Int = 0) -> Date { Cal.addMinutes(Cal.addDays(base, day), h * 60 + m) }

        @discardableResult
        func event(_ day: Int, _ title: String, _ from: (Int, Int)?, _ to: (Int, Int)?, _ tag: Tag?,
                   _ change: ((inout Item) -> Void)? = nil) -> Item {
            var item = Item(kind: .event, title: title)
            if let from {
                item.start = at(day, from.0, from.1)
                if let to { item.end = at(day, to.0, to.1) }
            } else {
                item.start = Cal.addDays(base, day)
                item.allDay = true
            }
            if let tag { item.tagIDs = [tag.id] }
            change?(&item)
            items.append(item)
            return item
        }

        /// Le premier jour de la semaine voulu (1 : dimanche), cinq semaines avant aujourd'hui.
        func firstDay(_ weekday: Int, later: Int = 0) -> Int {
            let origin = Cal.addDays(base, -35)
            return -35 + (weekday - Cal.weekday(origin) + 7) % 7 + later
        }

        // Ce qui revient chaque semaine, jusqu'à avant-hier ; les jours suivants sont écrits un par un.
        let stop = Cal.addDays(base, -2)
        func weekly(_ weekday: Int, _ title: String, _ from: (Int, Int)?, _ to: (Int, Int)?, _ tag: Tag?,
                    every: Repeat = .weekly, later: Int = 0) {
            event(firstDay(weekday, later: later), title, from, to, tag) { $0.repeatRule = every; $0.repeatUntil = stop }
        }
        let meeting = s("Papa – réunion hebdo", "Dad – weekly meeting", "パパ 定例MTG", "Papa – Wochenmeeting")
        let piano = s("Léa – piano", "Lily – piano", "ゆい ピアノ", "Lena – Klavier")
        let yoga = s("Maman – yoga", "Mom – yoga", "ママ ヨガ", "Mama – Yoga")
        let hair = s("Maman – coiffeur", "Mom – hairdresser", "ママ 美容院", "Mama – Friseur")
        let swim = s("Hugo – natation", "Noah – swimming", "そうた スイミング", "Ben – Schwimmen")
        let football = s("Hugo – football", "Noah – soccer", "そうた サッカー", "Ben – Fußball")
        let school = s("Réunion parents-profs", "Parents’ day at school", "授業参観", "Elternabend")
        let trip = s("Papa – déplacement", "Dad – business trip", "パパ 出張", "Papa – Dienstreise")
        let shopping = s("Courses en famille", "Family groceries", "家族で買い出し", "Familieneinkauf")
        let library = s("Léa – bibliothèque", "Lily – library", "ゆい 図書館", "Lena – Bücherei")
        let bread = s("Maman – atelier pain", "Mom – bread class", "ママ パン教室", "Mama – Brotbackkurs")

        weekly(3, meeting, (10, 0), (11, 0), papa)
        weekly(3, piano, (17, 0), (17, 45), lea)
        weekly(4, yoga, (18, 30), (19, 30), maman, every: .biweekly)
        weekly(4, hair, (14, 0), (15, 0), maman, every: .biweekly, later: 7)
        weekly(5, swim, (17, 0), (18, 0), hugo)
        weekly(6, school, (16, 0), (17, 0), hugo, every: .biweekly)
        weekly(6, trip, nil, nil, papa, every: .biweekly, later: 7)
        weekly(7, football, (10, 0), (11, 30), hugo)
        weekly(1, shopping, (11, 0), (12, 0), maman, every: .biweekly)
        weekly(1, library, (14, 0), (15, 0), lea, every: .biweekly, later: 7)

        // Hier
        event(-1, s("Maman – yoga du matin", "Mom – morning yoga", "ママ 朝ヨガ", "Mama – Morgenyoga"), (8, 0), (9, 0), maman)
        event(-1, s("Parc en famille", "Family time at the park", "家族で公園", "Familie im Park"), (14, 0), (16, 0), papa)

        // Aujourd'hui
        let figurine = s("Figurine collector : résultat du tirage", "Limited figure: lottery result", "限定フィギュア 抽選結果", "Sammelfigur: Ergebnis der Verlosung")
        event(0, figurine, nil, nil, nil)
        event(0, s("Aquarium en famille", "Family trip to the aquarium", "家族で水族館", "Familienausflug ins Aquarium"), (9, 30), (12, 30), papa) { item in
            item.place = Place(name: s("Aquarium du Port", "Harbor Aquarium", "みなと水族館", "Hafen-Aquarium"), lat: nil, lon: nil)
            item.travel = Travel(depart: 8 * 60 + 40, arrive: 9 * 60 + 20, mode: .transit)
            item.link = "https://example.com/billets"
            item.images = ["sample-ticket.jpg", "sample-plan.jpg"]
            item.reminder = 60
            item.belongings = [
                CheckLine(text: s("Billets (QR code)", "Tickets (QR code)", "チケット（QRコード）", "Tickets (QR-Code)"), done: true),
                CheckLine(text: s("Gourdes", "Water bottles", "水筒", "Trinkflaschen")),
                CheckLine(text: s("Appareil photo", "Camera", "カメラ", "Kamera")),
            ]
            item.note = s("Entrée à 9 h 30, 2 adultes et 2 enfants.", "Entry at 9:30, 2 adults and 2 children.", "入館9:30〜、大人2／子ども2。", "Einlass um 9:30 Uhr, 2 Erwachsene und 2 Kinder.")
        }
        event(0, shopping, (11, 0), (12, 0), maman)
        event(0, s("Hugo – vaccin", "Noah – vaccination", "そうた 予防接種", "Ben – Impfung"), (13, 30), (14, 30), hugo) { item in
            item.place = Place(name: s("Cabinet pédiatrique des Tilleuls", "Greenleaf Pediatrics", "みどり小児科", "Kinderarztpraxis Lindenhof"), lat: nil, lon: nil)
            item.travel = Travel(depart: 13 * 60 + 5, arrive: 13 * 60 + 25, mode: .transit)
            item.belongings = [CheckLine(text: s("Carnet de santé", "Health record", "母子手帳", "Impfpass"))]
        }
        event(0, s("Hugo – parc avec les copains", "Noah – park with friends", "そうた 友だちと公園", "Ben – Park mit Freunden"), (15, 0), (17, 0), hugo)

        func todo(_ day: Int?, _ title: String, _ time: (Int, Int)? = nil, _ tag: Tag? = nil, done: Bool = false) {
            var item = Item(kind: .todo, title: title)
            if let day {
                if let time { item.start = at(day, time.0, time.1) } else { item.start = Cal.addDays(base, day); item.allDay = true }
            }
            if let tag { item.tagIDs = [tag.id] }
            item.done = done
            items.append(item)
        }
        todo(0, s("Virer l’argent de la cantine", "Transfer the school lunch money", "給食費の口座に入金", "Essensgeld für die Schule überweisen"), (15, 0))
        todo(0, s("Rappeler le plombier", "Call the plumber back", "水道屋さんに折り返し", "Klempner zurückrufen"))
        todo(0, s("Poster le colis", "Mail the parcel", "荷物を発送", "Paket abschicken"), nil, nil, done: true)
        todo(-2, s("Renouveler la carte de bibliothèque", "Renew the library card", "図書カードの更新", "Büchereiausweis verlängern"), nil, lea)
        todo(nil, s("Trier les photos des vacances", "Sort the holiday photos", "旅行の写真を整理", "Urlaubsfotos sortieren"))
        todo(2, s("Répondre pour le dîner de l’asso", "RSVP for the club dinner", "懇親会の出欠を返信", "Für das Vereinsessen zusagen"))

        // Les jours qui viennent
        event(1, s("Hugo – fête du sport", "Noah – sports day", "そうた 運動会", "Ben – Sportfest"), (9, 0), (12, 0), hugo)
        event(1, meeting, (10, 0), (11, 0), papa)
        event(1, bread, (14, 0), (16, 0), maman)
        event(1, piano, (17, 0), (17, 45), lea)
        event(1, s("Papa – dîner client", "Dad – client dinner", "パパ 会食", "Papa – Kundenessen"), (19, 30), (21, 30), papa)
        todo(1, s("Acheter le cadeau de Mamie", "Buy Grandma’s present", "おばあちゃんのプレゼントを買う", "Geschenk für Oma kaufen"), nil, maman)
        event(2, s("Léa – ophtalmo", "Lily – eye doctor", "ゆい 眼科", "Lena – Augenarzt"), (10, 0), (10, 45), lea)
        event(2, yoga, (18, 30), (19, 30), maman)
        event(3, s("Figurine collector : retrait en boutique", "Limited figure: store pickup", "限定フィギュア 店頭受取", "Sammelfigur: Abholung im Laden"), nil, nil, nil)
        event(3, swim, (17, 0), (18, 0), hugo)
        event(4, s("Maman – déjeuner entre amies", "Mom – lunch with friends", "ママ ランチ会", "Mama – Mittagessen mit Freundinnen"), (12, 0), (14, 0), maman)
        event(4, s("Entretien individuel", "Parent-teacher talk", "個人面談", "Elterngespräch"), (16, 0), (16, 30), hugo)
        event(5, s("Papa – lavage de la voiture", "Dad – car wash", "パパ 洗車", "Papa – Autowäsche"), (9, 0), (10, 0), papa)
        event(5, football, (10, 0), (11, 30), hugo)
        event(5, s("Maman – thé avec une amie", "Mom – tea with a friend", "ママ 友だちとお茶", "Mama – Tee mit einer Freundin"), (15, 0), (16, 30), maman)
        event(6, library, (14, 0), (15, 0), lea)
        event(6, s("Maman – courses", "Mom – groceries", "ママ 買い出し", "Mama – Einkaufen"), (10, 0), (11, 0), maman)
        event(6, s("Cinéma en famille", "Family movie", "家族で映画", "Familienkino"), (16, 0), (18, 30), papa)
        event(6, s("Fin des vacances scolaires", "Last day of school break", "冬休み最終日", "Letzter Ferientag"), nil, nil, nil)
        event(6, s("Anniversaire de Mamie", "Grandma’s birthday", "おばあちゃんの誕生日", "Omas Geburtstag"), nil, nil, nil) { item in
            item.birthday = true
            item.repeatRule = .yearly
            item.emoji = "🎂"
        }
        event(7, s("Papa – déplacement à Lyon", "Dad – trip to Boston", "パパ 大阪出張", "Papa – Reise nach Hamburg"), nil, nil, papa)
        event(8, meeting, (10, 0), (11, 0), papa)
        event(8, bread, (14, 0), (16, 0), maman)
        event(8, school, (16, 0), (17, 0), hugo)
        event(8, piano, (17, 0), (17, 45), lea)
        event(8, s("Papa – salle de sport", "Dad – gym", "パパ ジム", "Papa – Fitnessstudio"), (20, 0), (21, 0), papa)
        todo(8, s("Rendre les livres", "Return the books", "本を返す", "Bücher zurückgeben"), nil, lea)
        event(9, s("Hugo – dermatologue", "Noah – dermatologist", "そうた 皮膚科", "Ben – Hautarzt"), (11, 0), (11, 30), hugo)
        event(9, yoga, (18, 30), (19, 30), maman)
        event(10, swim, (17, 0), (18, 0), hugo)
        event(10, s("Léa – cours d’essai de soutien", "Lily – trial tutoring class", "ゆい 塾 体験授業", "Lena – Probestunde Nachhilfe"), (17, 30), (18, 30), lea)
        event(10, s("Papa – pot entre collègues", "Dad – drinks with coworkers", "パパ 飲み会", "Papa – Feierabend mit Kollegen"), (19, 0), (21, 0), papa)
        event(11, hair, (14, 0), (15, 0), maman)
        event(12, football, (10, 0), (11, 30), hugo)
        event(12, s("Hugo – match", "Noah – match", "そうた 試合", "Ben – Spiel"), (14, 0), (16, 0), hugo)
        event(12, s("Léa – natation", "Lily – swimming", "ゆい スイミング", "Lena – Schwimmen"), (16, 30), (17, 30), lea)

        // En attente de confirmation
        event(8, s("Léa – soirée pyjama chez une amie", "Lily – sleepover with a friend", "ゆい 友だちとお泊まり会", "Lena – Übernachtung bei einer Freundin"), (15, 0), nil, lea) {
            $0.tentative = true
        }
        event(12, s("Dîner des parents d’élèves (le 9 ou le 16)", "Parents’ association dinner (9th or 16th)",
                    "【1/9 or 1/16】PTA 学年懇親会", "Essen der Elternvertretung (am 9. oder 16.)"), (18, 30), nil, nil) { $0.tentative = true }
        event(16, s("Séjour chez les grands-parents (dates à caler)", "Visit to the grandparents (dates to settle)",
                    "実家に帰省（日程調整中）", "Besuch bei den Großeltern (Termin offen)"), (10, 0), nil, nil) { $0.tentative = true }

        // Échéances et contrats
        func deadline(_ day: Int, _ title: String, _ amount: String, _ rule: Repeat) {
            var item = Item(kind: .deadline, title: title, start: Cal.addDays(base, day), allDay: true)
            item.amount = amount
            item.repeatRule = rule
            item.reminder = 24 * 60
            items.append(item)
        }
        deadline(4, s("Assurance auto : renouvellement", "Car insurance renewal", "自動車保険の更新", "Kfz-Versicherung: Verlängerung"), s("642 € par an", "$642 a year", "年額 64,200円", "642 € im Jahr"), .yearly)
        deadline(9, s("Abonnement vidéo", "Video streaming plan", "動画配信サービス", "Streaming-Abo"), s("13,49 € par mois", "$13.49 a month", "月額 1,490円", "13,49 € im Monat"), .monthly)
        deadline(40, s("Contrôle technique", "Vehicle inspection", "車検", "TÜV-Termin"), "", .none)

        // Notes
        func memo(_ title: String, _ note: String) {
            var item = Item(kind: .memo, title: title)
            item.note = note
            items.append(item)
        }
        memo(s("Wi-Fi des invités", "Guest Wi-Fi", "来客用Wi-Fi", "Gäste-WLAN"), s("Réseau : Maison-Invités\nMot de passe : à demander à Papa", "Network: Home-Guests\nPassword: ask Dad", "ネットワーク：Home-Guest\nパスワード：パパに聞く", "Netzwerk: Zuhause-Gast\nPasswort: Papa fragen"))
        memo(s("Idées de cadeaux", "Gift ideas", "プレゼント案", "Geschenkideen"), s("Mamie : un beau foulard\nHugo : des crampons", "Grandma: a nice scarf\nNoah: soccer cleats", "おばあちゃん：スカーフ\nそうた：スパイク", "Oma: ein schöner Schal\nBen: Fußballschuhe"))

        // Boîte de réception
        var note1 = Item(kind: .event, title: s("Mot de l’école : sortie au musée", "School note: museum outing", "学校だより：美術館見学", "Schulzettel: Museumsausflug"))
        note1.inbox = true
        note1.start = at(17, 9, 0)
        note1.note = s("Prévoir un pique-nique et une tenue de pluie.", "Bring a packed lunch and a raincoat.", "お弁当と雨具を持たせてください。", "Bitte Lunchpaket und Regenjacke mitgeben.")
        var note2 = Item(kind: .todo, title: s("Devis pour la toiture", "Roof repair quote", "屋根修理の見積もり", "Kostenvoranschlag fürs Dach"))
        note2.inbox = true
        items.append(note1)
        items.append(note2)

        return ([papa, maman, lea, hugo], items)
    }
}
