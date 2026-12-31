// Vérifie et dessine le widget de l'iPhone sur un Mac, sans téléphone.
//
//   swiftc -parse-as-library -O -o widget_render \
//       ios/SubflipWidget/WidgetData.swift ios/SubflipWidget/WidgetViews.swift tools/widget_render.swift
//   ./widget_render test/fixtures widget_assets/tiles <dossier des images>
//
// 1. Il relit les fiches d'exemple que l'app écrit (test/fixtures) comme le widget le fait, pour chacun des jours
//    d'exemple, et compare avec ce que l'app affiche ces jours-là. Une différence est une erreur.
// 2. Il dessine les cases du widget en images, pour les regarder.

import Foundation
#if canImport(SwiftUI) && canImport(AppKit)
import AppKit
import SwiftUI
#endif

var failures = 0

func expect(_ ok: Bool, _ what: @autoclosure () -> String) {
    if ok { return }
    failures += 1
    if failures <= 20 { print("DIFFÉRENCE  " + what()) }
}

func text(_ url: URL) -> String? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    return String(data: data, encoding: .utf8)
}

/// Compare, jour après jour, ce que le widget lit dans la fiche `name` avec ce que l'app affiche ces jours-là.
func checkDays(_ name: String, in fixtures: URL) {
    let data = WidgetData(text: text(fixtures.appendingPathComponent(name + ".json")))
    guard let raw = try? Data(contentsOf: fixtures.appendingPathComponent(name + "_days.json")),
          let days = (try? JSONSerialization.jsonObject(with: raw)) as? [[String: Any]], !days.isEmpty
    else {
        expect(false, "\(name) : jours d'exemple illisibles")
        return
    }
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone.current
    let before = failures
    for shown in days {
        guard let date = shown["date"] as? [Int], date.count == 3, let day = shown["day"] as? Int,
              let month = shown["month"] as? Int, let amount = shown["amount"] as? String,
              let rows = shown["rows"] as? [[String]]
        else {
            expect(false, "\(name) : jour d'exemple illisible")
            continue
        }
        let label = "\(name) \(date[0])-\(date[1])-\(date[2])"
        expect(WidgetData.epochDay(year: date[0], month: date[1], day: date[2]) == day, "\(label) : numéro du jour")
        // Le jour du téléphone, tard le soir comme tôt le matin.
        for hour in [0, 23] {
            let parts = DateComponents(year: date[0], month: date[1], day: date[2], hour: hour, minute: 30)
            if let moment = calendar.date(from: parts) {
                let today = WidgetData.today(moment)
                expect(today.day == day && today.month == month, "\(label) à \(hour) h : jour \(today.day), mois \(today.month)")
            }
        }
        expect(data.state(today: day) == .ready, "\(label) : la fiche ne suffit plus")
        let read = data.amount(today: day, month: month)
        expect(read == amount, "\(label) : reste « \(read) », l'app affiche « \(amount) »")
        let lines = data.rows(today: day, count: rows.count).map { [$0.name, $0.when, $0.price] }
        expect(lines == rows, "\(label) : \(lines) au lieu de \(rows)")
    }
    if failures == before { print("ok  \(name) : \(days.count) jours comparés à l'app") }
}

/// Les états du widget : rien d'écrit, verrouillé, fiche trop ancienne, aucun abonnement.
func checkStates(in fixtures: URL) {
    let sample = text(fixtures.appendingPathComponent("widget.json"))
    let day = WidgetData.epochDay(year: 2026, month: 12, day: 17)
    expect(day == 20804, "le 17 décembre 2026 est le jour \(day)")
    expect(WidgetData.epochDay(year: 1970, month: 1, day: 1) == 0, "le 1er janvier 1970")
    expect(WidgetData.epochDay(year: 2028, month: 2, day: 29) == 21243, "le 29 février 2028")
    expect(WidgetData(text: nil).state(today: day) == .setup, "sans fiche")
    expect(WidgetData(text: "pas une fiche").state(today: day) == .setup, "fiche illisible")
    expect(WidgetData(text: "[1, 2]").state(today: day) == .setup, "fiche d'une autre forme")
    let locked = WidgetData(text: text(fixtures.appendingPathComponent("widget_locked.json")))
    expect(locked.state(today: day) == .locked, "sans Subflip Pro")
    expect(locked.text("lock") == "Widgets come with Subflip Pro" && locked.text("unlock") == "Unlock", "textes du verrou")
    expect(locked.rows(today: day, count: 3).isEmpty, "sans Subflip Pro, aucun abonnement")
    let data = WidgetData(text: sample)
    expect(data.state(today: day) == .ready && !data.empty, "la fiche d'exemple")
    if let raw = sample?.data(using: .utf8), let json = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any],
       let until = json["until"] as? Int {
        expect(data.state(today: until) == .ready, "le dernier jour où la fiche suffit")
        expect(data.state(today: until + 1) == .stale, "le lendemain du dernier jour")
    } else {
        expect(false, "la fiche d'exemple ne dit pas jusqu'à quand elle suffit")
    }
    let first = data.rows(today: day, count: 1).first
    expect(first?.service == "spotify" && first?.letter == "S", "le dessin de Spotify : \(String(describing: first?.service))")
    let empty = WidgetData(text: text(fixtures.appendingPathComponent("widget_empty.json")))
    expect(empty.state(today: day) == .ready && empty.empty, "aucun abonnement")
    expect(empty.rows(today: day, count: 3).isEmpty, "aucun abonnement, aucun paiement")
    expect(empty.amount(today: day, month: 2026 * 12 + 11) == "$0.00", "aucun abonnement : \(empty.amount(today: day, month: 2026 * 12 + 11))")
    let long = WidgetData(text: text(fixtures.appendingPathComponent("widget_long.json")))
    let hand = long.rows(today: day, count: 2).last
    expect(hand?.service == nil && hand?.color == "#2f9e44" && hand?.letter == "S", "un abonnement saisi à la main")
    if failures == 0 { print("ok  états du widget") }
}

#if canImport(SwiftUI) && canImport(AppKit)
/// Dessine une case du widget telle qu'elle est le jour `date`, avec les marges que l'iPhone lui donne.
@MainActor
func draw(
    _ name: String, _ data: WidgetData, _ shape: WidgetShape, _ width: CGFloat, _ height: CGFloat,
    date: (Int, Int, Int) = (2026, 12, 17), dark: Bool = false, into folder: URL
) {
    let scheme: ColorScheme = dark ? .dark : .light
    let view = SubflipWidgetView(
        data: data,
        today: WidgetData.epochDay(year: date.0, month: date.1, day: date.2),
        month: date.0 * 12 + date.1 - 1,
        shape: shape
    )
    .padding(16)
    .frame(width: width, height: height)
    .background(widgetPaper(scheme))
    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    .environment(\.colorScheme, scheme)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 3
    guard let image = renderer.cgImage,
          let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]),
          (try? png.write(to: folder.appendingPathComponent(name + ".png"))) != nil
    else {
        print("image non dessinée : \(name)")
        return
    }
    print("image  \(name).png  \(image.width)x\(image.height)")
}

@MainActor
func drawAll(fixtures: URL, into folder: URL) {
    func sample(_ name: String) -> WidgetData {
        WidgetData(text: text(fixtures.appendingPathComponent(name + ".json")))
    }
    let en = sample("widget")
    let fr = sample("widget_fr")
    let long = sample("widget_long")
    // Les cases de l'iPhone : 148 de haut sur les plus petits écrans (141 quand l'affichage y est agrandi),
    // 158 sur la plupart, 170 sur les plus grands.
    draw("small", en, .small, 158, 158, into: folder)
    draw("small_141", en, .small, 141, 141, into: folder)
    draw("small_148", en, .small, 148, 148, into: folder)
    draw("small_170", en, .small, 170, 170, into: folder)
    draw("medium", en, .medium, 338, 158, into: folder)
    draw("medium_141", en, .medium, 292, 141, into: folder)
    draw("medium_148", en, .medium, 321, 148, into: folder)
    draw("medium_170", en, .medium, 364, 170, into: folder)
    draw("medium_fr_141", fr, .medium, 292, 141, into: folder)
    draw("medium_fr_148", fr, .medium, 321, 148, into: folder)
    draw("small_today", en, .small, 158, 158, date: (2026, 12, 18), into: folder)
    draw("medium_end", en, .medium, 338, 158, date: (2026, 12, 29), into: folder)
    draw("small_fr", fr, .small, 158, 158, into: folder)
    draw("medium_fr", fr, .medium, 338, 158, into: folder)
    draw("small_long", long, .small, 148, 148, into: folder)
    draw("medium_long", long, .medium, 321, 148, into: folder)
    draw("small_dark", en, .small, 158, 158, dark: true, into: folder)
    draw("medium_dark", en, .medium, 338, 158, dark: true, into: folder)
    draw("medium_long_dark", long, .medium, 338, 158, dark: true, into: folder)
    draw("locked_small", sample("widget_locked"), .small, 158, 158, into: folder)
    draw("locked_medium", sample("widget_locked"), .medium, 338, 158, into: folder)
    draw("locked_small_fr", sample("widget_locked_fr"), .small, 148, 148, into: folder)
    draw("locked_dark", sample("widget_locked"), .small, 158, 158, dark: true, into: folder)
    draw("empty_small", sample("widget_empty"), .small, 158, 158, into: folder)
    draw("empty_medium", sample("widget_empty"), .medium, 338, 158, into: folder)
    draw("setup", WidgetData(text: nil), .small, 158, 158, into: folder)
    draw("stale", en, .medium, 338, 158, date: (2028, 6, 1), into: folder)
}
#endif

@main
enum Tool {
    @MainActor
    static func main() {
        let arguments = CommandLine.arguments
        guard arguments.count >= 2 else {
            print("usage : widget_render <fiches d'exemple> [<dessins des services> <dossier des images>]")
            exit(2)
        }
        let fixtures = URL(fileURLWithPath: arguments[1], isDirectory: true)
        checkStates(in: fixtures)
        checkDays("widget", in: fixtures)
        checkDays("widget_fr", in: fixtures)
        if failures > 0 {
            print("ÉCHEC  \(failures) différence(s) avec l'app")
            exit(1)
        }
        #if canImport(SwiftUI) && canImport(AppKit)
        if arguments.count >= 4 {
            Tiles.directory = URL(fileURLWithPath: arguments[2], isDirectory: true)
            let folder = URL(fileURLWithPath: arguments[3], isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            drawAll(fixtures: fixtures, into: folder)
        }
        #endif
    }
}
