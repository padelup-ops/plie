// SAVEGIF : l'éditeur. Couper, recadrer, changer la vitesse, jouer à l'envers ou en boomerang, écrire un texte.
// L'aperçu est fabriqué par le moteur d'export : ce qu'on voit est ce qu'on enregistre.
import SwiftUI
import UIKit

struct EditorView: View {
    let id: String
    @State private var edit = EditSettings()
    @State private var info: VideoInfo?
    @State private var strip: [CGImage] = []
    @State private var preview: RenderedFrames?
    @State private var token = 0
    @State private var rendering: Task<Void, Never>?
    @State private var options = ExportPrefs.load()
    @State private var job = Job()
    @State private var share: ShareItem?
    private let files = LibraryFiles.shared

    private var video: URL { files.mediaURL(id) }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                previewArea
                if let info {
                    trim(info)
                    row(tr("Frame", "Cadre")) {
                        ForEach(CropPreset.allCases, id: \.self) { preset in
                            Chip(title: preset.label, selected: edit.crop == preset) { edit.crop = preset }
                        }
                    }
                    row(tr("Speed", "Vitesse")) {
                        ForEach([0.5, 1, 1.5, 2], id: \.self) { speed in
                            Chip(title: speed == 1 ? "1×" : String(format: "%g×", speed), selected: edit.speed == speed) { edit.speed = speed }
                        }
                    }
                    row(tr("Playback", "Lecture")) {
                        ForEach(LoopMode.allCases, id: \.self) { mode in
                            Chip(title: mode.label, selected: edit.loop == mode) { edit.loop = mode }
                        }
                    }
                    caption
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.white)
        .navigationTitle(tr("Edit", "Éditer"))
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .sheet(item: $share) { ActivityView(url: $0.url) }
        .onChange(of: edit) { _, _ in
            // En ralenti ou en boomerang, on peut garder moins de vidéo : la coupe se resserre toute seule.
            let longest = (edit.loop == .boomerang ? FramePlan.maxSeconds / 2 : FramePlan.maxSeconds) * edit.speed
            if edit.end - edit.start > longest + 0.001 { edit.end = edit.start + longest }
            schedulePreview()
        }
        .onChange(of: options) { _, new in ExportPrefs.save(new) }
        .task { await load() }
        .onDisappear { rendering?.cancel() }
    }

    private var previewArea: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.mist)
            if let preview {
                AnimatedFramesView(frames: preview.images, delay: preview.delay, token: token)
                    .padding(6)
                    .accessibilityLabel(tr("Preview", "Aperçu"))
            } else {
                ProgressView().tint(Theme.forest)
            }
        }
        .frame(height: 300)
    }

    private func trim(_ info: VideoInfo) -> some View {
        // La durée jouée ne dépasse pas 15 s : en accéléré on peut donc garder plus de vidéo.
        let longest = (edit.loop == .boomerang ? FramePlan.maxSeconds / 2 : FramePlan.maxSeconds) * edit.speed
        return VStack(spacing: 6) {
            HStack {
                FieldLabel(text: tr("Trim", "Couper"))
                Text(String(format: "%.1f – %.1f s", edit.start, edit.end))
                    .font(.system(size: 12, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(Theme.gray)
                    .padding(.trailing, 6)
            }
            TrimBar(duration: info.duration, start: $edit.start, end: $edit.end, strip: strip, maxLength: longest)
        }
    }

    private func row<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 6) {
            FieldLabel(text: title)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) { content() }
            }
        }
    }

    private var caption: some View {
        VStack(spacing: 6) {
            FieldLabel(text: tr("Text", "Texte"))
            HStack(spacing: 8) {
                TextField(tr("Add a caption…", "Ajoute un texte…"), text: $edit.caption)
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.forest)
                    .submitLabel(.done)
                    .padding(.horizontal, 16)
                    .frame(height: 44)
                    .background(Theme.mist, in: Capsule())
                PillToggle(options: [(value: true, label: tr("Top", "Haut")), (value: false, label: tr("Bottom", "Bas"))],
                           selection: $edit.captionTop)
                    .frame(width: 130)
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            if job.busy { ProgressView(value: job.progress).tint(Theme.forest) }
            if !job.status.isEmpty {
                Text(job.status)
                    .font(.system(size: 13, weight: job.isError ? .semibold : .regular))
                    .foregroundStyle(job.isError ? Theme.red : Theme.gray)
                    .multilineTextAlignment(.center)
            }
            HStack(spacing: 8) {
                PillToggle(options: [(value: ExportOptions.Format.gif, label: "GIF"), (value: ExportOptions.Format.mp4, label: "MP4")],
                           selection: $options.format)
                    .frame(width: 120)
                Button {
                    Task { await export(toShare: true) }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .buttonStyle(PillButtonStyle(kind: .soft, compact: true))
                .accessibilityLabel(tr("Share", "Partager"))
                Button {
                    Task { await export(toShare: false) }
                } label: {
                    Label(tr("Save", "Enregistrer"), systemImage: "square.and.arrow.down")
                }
                .buttonStyle(PillButtonStyle())
            }
            .disabled(job.busy || info == nil)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.white)
    }

    private func load() async {
        guard info == nil, let loaded = try? await FrameRenderer.info(video) else { return }
        info = loaded
        var first = EditSettings()
        first.end = min(loaded.duration, FramePlan.maxSeconds)
        if Shot.route == "editor" {
            // Capture : un montage déjà fait, pour montrer ce que l'éditeur sait faire.
            first.crop = .square
            first.loop = .boomerang
            first.caption = tr("when it finally works", "quand ça marche enfin")
        }
        edit = first
        schedulePreview()
        strip = await FrameRenderer.strip(url: video, count: 8)
    }

    private func schedulePreview() {
        rendering?.cancel()
        let edit = edit
        rendering = Task {
            try? await Task.sleep(nanoseconds: 250_000_000)
            guard !Task.isCancelled else { return }
            var spec = RenderSpec()
            spec.edit = edit
            spec.maxWidth = 360
            spec.fps = 10
            if let frames = try? await FrameRenderer.render(url: video, spec: spec), !Task.isCancelled {
                preview = frames
                token += 1
            }
        }
    }

    /// Le montage tel qu'il part à l'export : une coupe qui garde tout redevient « pas de coupe ».
    private func finalEdit() -> EditSettings {
        var final = edit
        if let info, final.start <= 0.01, final.end >= info.duration - 0.01 {
            final.start = 0
            final.end = 0
        }
        return final
    }

    private func export(toShare: Bool) async {
        guard ProStore.shared.allow(.editor) else { return }
        let options = options
        let final = finalEdit()
        let name = "savegif-" + id + "-edit"
        let start = options.format == .gif ? tr("Making your GIF…", "Création du GIF…") : tr("Making the video…", "Création de la vidéo…")
        await job.run(start) { progress in
            let result = try await Exporter.export(video: video, edit: final, options: options, name: name, progress: progress)
            if toShare {
                share = ShareItem(url: result.url)
                return sizeText(result.bytes) + ProStore.shared.used()
            }
            try await PhotoSaver.save(result.url, isVideo: options.format == .mp4)
            return savedText(result) + ProStore.shared.used()
        }
    }
}

/// La bande de découpe : on fait glisser le début ou la fin, selon le bord le plus proche du doigt.
struct TrimBar: View {
    var duration: Double
    @Binding var start: Double
    @Binding var end: Double
    var strip: [CGImage]
    /// Longueur maximale de la coupe, en secondes de vidéo.
    var maxLength: Double

    @State private var moving: Int?
    private let height: CGFloat = 54

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let x0 = position(start, width), x1 = position(end, width)
            ZStack(alignment: .leading) {
                HStack(spacing: 0) {
                    ForEach(strip.indices, id: \.self) { i in
                        Image(decorative: strip[i], scale: 1)
                            .resizable()
                            .scaledToFill()
                            .frame(width: width / CGFloat(max(strip.count, 1)), height: height)
                            .clipped()
                    }
                }
                .frame(width: width, height: height, alignment: .leading)
                .background(Theme.mist)
                Rectangle().fill(Color.white.opacity(0.75)).frame(width: max(0, x0), height: height)
                Rectangle().fill(Color.white.opacity(0.75)).frame(width: max(0, width - x1), height: height).offset(x: x1)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.forest, lineWidth: 3)
                    .frame(width: max(6, x1 - x0 - 3), height: height - 3)
                    .offset(x: x0 + 1.5)
                grip.offset(x: x0 + 3)
                grip.offset(x: x1 - 13)
            }
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag($0.location.x, width) }
                    .onEnded { _ in moving = nil }
            )
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(tr("Trim", "Couper"))
        .accessibilityValue(String(format: "%.1f – %.1f s", start, end))
        .accessibilityAdjustableAction { direction in
            let step = max(0.1, duration / 20)
            let wanted = direction == .increment ? end + step : end - step
            end = min(duration, max(start + min(0.3, duration), min(wanted, start + maxLength)))
        }
    }

    private var grip: some View {
        Capsule().fill(Theme.forest).frame(width: 10, height: 26)
    }

    private func position(_ time: Double, _ width: CGFloat) -> CGFloat {
        guard duration > 0 else { return 0 }
        return CGFloat(min(max(time / duration, 0), 1)) * width
    }

    private func drag(_ x: CGFloat, _ width: CGFloat) {
        guard width > 0, duration > 0 else { return }
        let time = Double(min(max(x / width, 0), 1)) * duration
        if moving == nil { moving = abs(time - start) <= abs(time - end) ? 0 : 1 }
        let shortest = min(0.3, duration)
        if moving == 0 {
            start = max(0, min(time, end - shortest))
            if end - start > maxLength { end = start + maxLength }
        } else {
            end = min(duration, max(time, start + shortest))
            if end - start > maxLength { start = end - maxLength }
        }
    }
}
