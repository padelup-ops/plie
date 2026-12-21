// SwitchPakGuide.swift
// RetroCartridge
//
// The Switch Pak's step-by-step guide, drawn on the console's screen like an
// old game manual: what the cartridge needs from the player's own console
// (keys, firmware, games), how to add each, and how to play. It opens by
// itself the first time, and from "? HOW TO SET UP" in the list.
// D-Pad left / right or A turn the pages; B closes it.
//
// The text is in the app's seven languages here (the Game Pak screens draw
// their own text in the pixel font).

import SwiftUI

enum SwitchPakGuide {
    struct Page {
        let title: String
        let body: String
    }

    /// The page turn hint, the "page n / m" label and the closing hint.
    struct Chrome {
        let header: String
        let turn: String
        let close: String
        let done: String
    }

    static var pages: [Page] { text(for: language).pages }

    /// The guide's row in the Switch Pak's list, and the hint under the list when it's selected.
    static var row: (label: String, hint: String) {
        switch language {
        case "fr": return ("? COMMENT ÇA MARCHE", "A : OUVRIR LE GUIDE PAS À PAS")
        case "de": return ("? SO GEHT'S", "A: ANLEITUNG ÖFFNEN")
        case "es": return ("? CÓMO EMPEZAR", "A: ABRIR LA GUÍA PASO A PASO")
        case "ja": return ("? つかいかた", "A：ガイドをひらく")
        case "ko": return ("? 사용 방법", "A: 단계별 가이드 열기")
        case "zh": return ("? 使用方法", "A：打开分步指南")
        default: return ("? HOW TO SET UP", "A: OPEN THE STEP-BY-STEP GUIDE")
        }
    }
    static var chrome: Chrome { text(for: language).chrome }

    private static var language: String {
        let code = Locale.preferredLanguages.first ?? "en"
        if code.hasPrefix("zh") { return "zh" }
        return String(code.prefix(2))
    }

    /// Seen once: it doesn't open by itself again.
    static var seen: Bool {
        get { UserDefaults.standard.bool(forKey: "switchPakGuideSeen") }
        set { UserDefaults.standard.set(newValue, forKey: "switchPakGuideSeen") }
    }

    // MARK: - Drawing

    static func draw(page index: Int, context: inout GraphicsContext, size: CGSize) {
        let all = pages
        let i = min(max(index, 0), all.count - 1)
        let page = all[i]
        let c = chrome
        let u = min(size.width, size.height) / 20
        let ink = Color(hex: "#9FE7FF")
        let amber = Color(hex: "#FFB703")
        let teal = Color(hex: "#2EC4B6")

        // A manual's header bar: the guide's name and the page number.
        let bar = CGRect(x: 0, y: 0, width: size.width, height: u * 1.6)
        context.fill(Path(bar), with: .color(teal.opacity(0.85)))
        context.draw(Text(c.header).font(.pixel(u * 0.62, bold: true)).foregroundColor(Color(hex: "#0B2A27")),
                     at: CGPoint(x: u * 0.8, y: bar.midY), anchor: .leading)
        context.draw(Text("\(i + 1)/\(all.count)").font(.pixel(u * 0.62, bold: true)).foregroundColor(Color(hex: "#0B2A27")),
                     at: CGPoint(x: size.width - u * 0.8, y: bar.midY), anchor: .trailing)

        // The page dots.
        let dot = u * 0.32, gap = u * 0.28
        let dotsWidth = CGFloat(all.count) * dot + CGFloat(all.count - 1) * gap
        var x = (size.width - dotsWidth) / 2
        for n in 0..<all.count {
            let r = CGRect(x: x, y: bar.maxY + u * 0.55, width: dot, height: dot)
            context.fill(Path(r), with: .color(n == i ? amber : ink.opacity(0.25)))
            x += dot + gap
        }

        // The title, then the text, wrapped in the screen's width.
        let side = u * 1.1
        let titleY = bar.maxY + u * 1.5
        context.draw(Text(page.title).font(.pixel(u * 0.95, bold: true)).foregroundColor(amber),
                     in: CGRect(x: side, y: titleY, width: size.width - side * 2, height: u * 2.6))
        let bodyTop = titleY + u * 2.4
        let footH = u * 1.6
        context.draw(Text(page.body).font(.pixel(u * 0.62)).foregroundColor(ink),
                     in: CGRect(x: side, y: bodyTop, width: size.width - side * 2, height: size.height - bodyTop - footH - u * 0.4))

        // How to turn the pages.
        let last = i == all.count - 1
        let foot = last ? c.done : (i == 0 ? c.turn : "◀ ▶  \(c.turn)   B: \(c.close)")
        context.draw(Text(foot).font(.pixel(u * 0.5)).foregroundColor(ink.opacity(0.6)),
                     at: CGPoint(x: size.width / 2, y: size.height - u * 0.9))
    }

    // MARK: - Text

    private static func text(for lang: String) -> (pages: [Page], chrome: Chrome) {
        switch lang {
        case "fr":
            return ([
                Page(title: "BIENVENUE DANS LA SWITCH PAK",
                     body: "Elle joue à VOS PROPRES jeux Switch.\n\nIl lui faut 3 choses de votre console :\n1. ses clés\n2. son firmware\n3. vos jeux\n\nRetroFold n'en fournit aucune."),
                Page(title: "ÉTAPE 1 · COPIER VOS CLÉS",
                     body: "Sur votre Switch, lancez un outil homebrew qui copie les clés. Il enregistre prod.keys et title.keys sur la carte SD de la console.\n\nMettez les deux fichiers sur votre iPhone (Fichiers, iCloud Drive ou AirDrop)."),
                Page(title: "ÉTAPE 2 · AJOUTER LES CLÉS",
                     body: "Dans la Switch Pak, choisissez « + ADD KEYS, FIRMWARE OR GAMES » et appuyez sur A.\n\nDans Fichiers, sélectionnez prod.keys et title.keys.\n\nEn haut, KEYS OK s'affiche."),
                Page(title: "ÉTAPE 3 · LE FIRMWARE",
                     body: "Copiez aussi le firmware de votre console : un dossier plein de fichiers .nca, ou un .zip.\n\nMettez-le sur votre iPhone et ajoutez-le pareil : choisissez le dossier ou le .zip.\n\nFIRMWARE OK s'affiche."),
                Page(title: "ÉTAPE 4 · VOS JEUX",
                     body: "Copiez vos cartouches et vos jeux eShop en .nsp, .nsz ou .xci (homebrew : .nro).\n\nAjoutez-les pareil. Un gros jeu met une minute à se copier.\n\nIls apparaissent dans la liste."),
                Page(title: "ÉTAPE 5 · JOUER",
                     body: "Choisissez un jeu, puis A.\n\nCroix : stick gauche. A B X Y, L R, ZL ZR comme sur la Switch. START = +, SELECT = −.\n\nSELECT deux fois : le menu de RetroFold. Une manette, c'est encore mieux."),
                Page(title: "BON À SAVOIR",
                     body: "Pas de JIT sur iPhone : les gros jeux 3D sont lents. Les jeux 2D, indés et homebrews tournent le mieux.\n\nSur iPhone Duo, ouvrez-le pour choisir des fichiers.\n\nVos clés et vos jeux restent sur votre iPhone."),
            ], Chrome(header: "GUIDE SWITCH PAK", turn: "A : SUITE", close: "FERMER", done: "A OU B : C'EST PARTI !"))
        case "de":
            return ([
                Page(title: "WILLKOMMEN IM SWITCH PAK",
                     body: "Es spielt DEINE EIGENEN Switch-Spiele.\n\nEs braucht 3 Dinge von deiner Konsole:\n1. ihre Schlüssel\n2. ihre Firmware\n3. deine Spiele\n\nRetroFold liefert nichts davon mit."),
                Page(title: "SCHRITT 1 · SCHLÜSSEL SICHERN",
                     body: "Starte auf deiner Switch ein Homebrew-Tool, das die Schlüssel sichert. Es legt prod.keys und title.keys auf der SD-Karte ab.\n\nKopiere beide Dateien aufs iPhone (Dateien, iCloud Drive oder AirDrop)."),
                Page(title: "SCHRITT 2 · SCHLÜSSEL HINZUFÜGEN",
                     body: "Wähle im Switch Pak „+ ADD KEYS, FIRMWARE OR GAMES“ und drücke A.\n\nWähle in Dateien prod.keys und title.keys.\n\nOben erscheint KEYS OK."),
                Page(title: "SCHRITT 3 · FIRMWARE",
                     body: "Sichere auch die Firmware deiner Konsole: ein Ordner voller .nca-Dateien oder eine .zip.\n\nKopiere sie aufs iPhone und füge sie genauso hinzu.\n\nFIRMWARE OK erscheint."),
                Page(title: "SCHRITT 4 · DEINE SPIELE",
                     body: "Sichere deine Module und eShop-Spiele als .nsp, .nsz oder .xci (Homebrew: .nro).\n\nFüge sie genauso hinzu. Große Spiele brauchen eine Minute.\n\nSie erscheinen in der Liste."),
                Page(title: "SCHRITT 5 · SPIELEN",
                     body: "Wähle ein Spiel, dann A.\n\nSteuerkreuz: linker Stick. A B X Y, L R, ZL ZR wie auf der Switch. START = +, SELECT = −.\n\nZweimal SELECT: RetroFolds Menü. Ein Controller ist am besten."),
                Page(title: "GUT ZU WISSEN",
                     body: "Kein JIT auf dem iPhone: aufwendige 3D-Spiele laufen langsam. 2D-, Indie- und Homebrew-Spiele laufen am besten.\n\nAm iPhone Duo: zum Auswählen von Dateien aufklappen.\n\nSchlüssel und Spiele bleiben auf deinem iPhone."),
            ], Chrome(header: "SWITCH PAK ANLEITUNG", turn: "A: WEITER", close: "SCHLIESSEN", done: "A ODER B: LOS GEHT'S!"))
        case "es":
            return ([
                Page(title: "BIENVENIDO AL SWITCH PAK",
                     body: "Juega a TUS PROPIOS juegos de Switch.\n\nNecesita 3 cosas de tu consola:\n1. sus claves\n2. su firmware\n3. tus juegos\n\nRetroFold no incluye ninguna."),
                Page(title: "PASO 1 · COPIA TUS CLAVES",
                     body: "En tu Switch, abre una herramienta homebrew que copie las claves. Guarda prod.keys y title.keys en la tarjeta SD.\n\nPasa los dos archivos a tu iPhone (Archivos, iCloud Drive o AirDrop)."),
                Page(title: "PASO 2 · AÑADE LAS CLAVES",
                     body: "En el Switch Pak, elige «+ ADD KEYS, FIRMWARE OR GAMES» y pulsa A.\n\nEn Archivos, elige prod.keys y title.keys.\n\nArriba aparece KEYS OK."),
                Page(title: "PASO 3 · EL FIRMWARE",
                     body: "Copia también el firmware de tu consola: una carpeta llena de archivos .nca, o un .zip.\n\nPásalo a tu iPhone y añádelo igual.\n\nAparece FIRMWARE OK."),
                Page(title: "PASO 4 · TUS JUEGOS",
                     body: "Copia tus cartuchos y juegos de la eShop en .nsp, .nsz o .xci (homebrew: .nro).\n\nAñádelos igual. Un juego grande tarda un minuto.\n\nAparecen en la lista."),
                Page(title: "PASO 5 · A JUGAR",
                     body: "Elige un juego y pulsa A.\n\nCruceta: stick izquierdo. A B X Y, L R, ZL ZR como en la Switch. START = +, SELECT = −.\n\nSELECT dos veces: el menú de RetroFold. Un mando es lo mejor."),
                Page(title: "BUENO SABERLO",
                     body: "Sin JIT en iPhone: los juegos 3D exigentes van lentos. Los juegos 2D, indies y homebrew van mejor.\n\nEn iPhone Duo, ábrelo para elegir archivos.\n\nTus claves y juegos se quedan en tu iPhone."),
            ], Chrome(header: "GUÍA SWITCH PAK", turn: "A: SIGUIENTE", close: "CERRAR", done: "A O B: ¡A JUGAR!"))
        case "ja":
            return ([
                Page(title: "SWITCH PAKへようこそ",
                     body: "お持ちのSwitchのゲームを遊べます。\n\n本体から次の3つが必要です：\n1. キー\n2. ファームウェア\n3. ゲーム\n\nRetroFoldにはどれも含まれていません。"),
                Page(title: "ステップ1・キーを吸い出す",
                     body: "お持ちのSwitchで、キーを吸い出すHomebrewツールを起動します。SDカードにprod.keysとtitle.keysが保存されます。\n\n2つのファイルをiPhoneへ（ファイル、iCloud Drive、AirDrop）。"),
                Page(title: "ステップ2・キーを追加",
                     body: "Switch Pakで「+ ADD KEYS, FIRMWARE OR GAMES」を選び、Aを押します。\n\nファイルでprod.keysとtitle.keysを選びます。\n\n上にKEYS OKと表示されます。"),
                Page(title: "ステップ3・ファームウェア",
                     body: "本体のファームウェアも吸い出します（.ncaファイルのフォルダ、または.zip）。\n\niPhoneに移して同じように追加します。\n\nFIRMWARE OKと表示されます。"),
                Page(title: "ステップ4・ゲーム",
                     body: "ゲームカードやeShopのゲームを.nsp、.nsz、.xciのいずれかで用意します（Homebrewは.nro）。\n\n同じように追加します。大きなゲームは1分ほどかかります。"),
                Page(title: "ステップ5・あそぶ",
                     body: "ゲームを選んでA。\n\n十字キー：左スティック。A B X Y、L R、ZL ZRはSwitchと同じ。START = +、SELECT = −。\n\nSELECTを2回：RetroFoldのメニュー。コントローラーがおすすめです。"),
                Page(title: "知っておくこと",
                     body: "iPhoneではJITが使えないため、重い3Dゲームは遅くなります。2D、インディー、Homebrewが快適です。\n\niPhone Duoでは開いてからファイルを選びます。\n\nキーとゲームはiPhoneの中だけに保存されます。"),
            ], Chrome(header: "SWITCH PAK ガイド", turn: "A：つぎへ", close: "とじる", done: "AかB：はじめよう！"))
        case "ko":
            return ([
                Page(title: "SWITCH PAK에 오신 것을 환영합니다",
                     body: "직접 가진 Switch 게임을 플레이합니다.\n\n본체에서 3가지가 필요합니다:\n1. 키\n2. 펌웨어\n3. 게임\n\nRetroFold에는 아무것도 포함되어 있지 않습니다."),
                Page(title: "1단계 · 키 추출",
                     body: "내 Switch에서 키 추출 홈브루 도구를 실행합니다. SD 카드에 prod.keys와 title.keys가 저장됩니다.\n\n두 파일을 iPhone으로 옮기세요 (파일, iCloud Drive, AirDrop)."),
                Page(title: "2단계 · 키 추가",
                     body: "Switch Pak에서 \"+ ADD KEYS, FIRMWARE OR GAMES\"를 고르고 A를 누릅니다.\n\n파일에서 prod.keys와 title.keys를 선택합니다.\n\n위에 KEYS OK가 표시됩니다."),
                Page(title: "3단계 · 펌웨어",
                     body: "본체 펌웨어도 추출합니다 (.nca 파일 폴더 또는 .zip).\n\niPhone으로 옮겨 같은 방법으로 추가합니다.\n\nFIRMWARE OK가 표시됩니다."),
                Page(title: "4단계 · 게임",
                     body: "게임 카드와 eShop 게임을 .nsp, .nsz 또는 .xci로 추출합니다 (홈브루: .nro).\n\n같은 방법으로 추가합니다. 큰 게임은 1분 정도 걸립니다."),
                Page(title: "5단계 · 플레이",
                     body: "게임을 고르고 A.\n\n십자키: 왼쪽 스틱. A B X Y, L R, ZL ZR은 Switch와 같습니다. START = +, SELECT = −.\n\nSELECT 두 번: RetroFold 메뉴. 컨트롤러를 추천합니다."),
                Page(title: "알아두세요",
                     body: "iPhone에서는 JIT가 없어 무거운 3D 게임은 느립니다. 2D, 인디, 홈브루 게임이 가장 잘 돌아갑니다.\n\niPhone Duo는 펼친 뒤 파일을 고르세요.\n\n키와 게임은 iPhone에만 저장됩니다."),
            ], Chrome(header: "SWITCH PAK 가이드", turn: "A: 다음", close: "닫기", done: "A 또는 B: 시작!"))
        case "zh":
            return ([
                Page(title: "欢迎使用 SWITCH PAK",
                     body: "它能玩你自己的 Switch 游戏。\n\n需要你主机里的 3 样东西：\n1. 密钥\n2. 固件\n3. 你的游戏\n\nRetroFold 不提供其中任何一样。"),
                Page(title: "第 1 步 · 导出密钥",
                     body: "在你的 Switch 上运行导出密钥的自制工具，它会把 prod.keys 和 title.keys 存到 SD 卡上。\n\n把这两个文件传到 iPhone（文件、iCloud 云盘或隔空投送）。"),
                Page(title: "第 2 步 · 添加密钥",
                     body: "在 Switch Pak 中选择“+ ADD KEYS, FIRMWARE OR GAMES”，按 A。\n\n在“文件”中选择 prod.keys 和 title.keys。\n\n顶部会显示 KEYS OK。"),
                Page(title: "第 3 步 · 固件",
                     body: "同样导出主机的固件（一个装满 .nca 文件的文件夹，或一个 .zip）。\n\n传到 iPhone，用同样的方法添加。\n\n会显示 FIRMWARE OK。"),
                Page(title: "第 4 步 · 你的游戏",
                     body: "把你的游戏卡带和 eShop 游戏导出为 .nsp、.nsz 或 .xci（自制程序：.nro）。\n\n用同样的方法添加。大游戏需要一分钟左右。"),
                Page(title: "第 5 步 · 开玩",
                     body: "选择游戏，按 A。\n\n十字键：左摇杆。A B X Y、L R、ZL ZR 与 Switch 相同。START = +，SELECT = −。\n\n按两次 SELECT：RetroFold 菜单。推荐使用手柄。"),
                Page(title: "须知",
                     body: "iPhone 上没有 JIT：要求高的 3D 游戏会很慢。2D、独立和自制游戏运行最好。\n\niPhone Duo 请展开后再选择文件。\n\n你的密钥和游戏只保存在你的 iPhone 上。"),
            ], Chrome(header: "SWITCH PAK 指南", turn: "A：下一页", close: "关闭", done: "A 或 B：开始吧！"))
        default:
            return ([
                Page(title: "WELCOME TO THE SWITCH PAK",
                     body: "It plays YOUR OWN Switch games.\n\nIt needs 3 things from your own console:\n1. its keys\n2. its firmware\n3. your games\n\nRetroFold includes none of them."),
                Page(title: "STEP 1 · DUMP YOUR KEYS",
                     body: "On your own Switch, run a key-dumping homebrew tool. It saves prod.keys and title.keys on the console's SD card.\n\nCopy both files to your iPhone (Files, iCloud Drive or AirDrop)."),
                Page(title: "STEP 2 · ADD THE KEYS",
                     body: "In the Switch Pak, pick \"+ ADD KEYS, FIRMWARE OR GAMES\" and press A.\n\nIn Files, select prod.keys and title.keys.\n\nThe top line turns to KEYS OK."),
                Page(title: "STEP 3 · FIRMWARE",
                     body: "Dump your console's firmware too: a folder full of .nca files, or a .zip.\n\nCopy it to your iPhone and add it the same way: pick the folder or the .zip.\n\nYou'll see FIRMWARE OK."),
                Page(title: "STEP 4 · YOUR GAMES",
                     body: "Dump your game cards and eShop games as .nsp, .nsz or .xci (homebrew: .nro).\n\nAdd them the same way. A big game takes a minute to copy.\n\nThey show up in the list."),
                Page(title: "STEP 5 · PLAY",
                     body: "Pick a game and press A.\n\nD-Pad: left stick. A B X Y, L R, ZL ZR as on the Switch. START = +, SELECT = −.\n\nSELECT twice: RetroFold's menu. A game controller works best."),
                Page(title: "GOOD TO KNOW",
                     body: "No JIT on iPhone: demanding 3D games run slowly. 2D games, indies and homebrew run best.\n\nOn iPhone Duo, open it to pick files.\n\nYour keys and games stay on your iPhone."),
            ], Chrome(header: "SWITCH PAK GUIDE", turn: "A: NEXT", close: "CLOSE", done: "A OR B: LET'S PLAY!"))
        }
    }
}
