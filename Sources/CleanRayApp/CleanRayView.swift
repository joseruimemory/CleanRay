import AppKit
import CleanRayCore
import SwiftUI
import UniformTypeIdentifiers

struct CleanRayView: View {
    @Bindable var vm: CleanRayViewModel
    @State private var isDropTargeted = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topDeck.overlay(alignment: .bottom) { hairline }
                chamberView.overlay(alignment: .bottom) { hairline }
                controlDeck.overlay(alignment: .bottom) { hairline }
                triggerDeck
            }
            .background(CLTheme.chassisGradient)

            CLMatteGrainOverlay()
            CLDebugGridOverlay()
        }
        .frame(width: CLTheme.windowWidth, height: CLTheme.windowHeight)
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in handleDrop(providers) }
    }

    private var hairline: some View { Rectangle().fill(CLTheme.hairline).frame(height: 1) }

    // MARK: - Top Strip (40 pt)

    private var topDeck: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle().fill(CLTheme.recess).frame(width: 10, height: 10)
                    .overlay(Circle().strokeBorder(CLTheme.hairlineStrong, lineWidth: 0.75))
                Circle()
                    .fill(vm.isZapping ? CLTheme.rayVermilion : (vm.currentResult != nil ? CLTheme.plasmaMint : (vm.sourceURL != nil ? CLTheme.rayAmber : CLTheme.inkMuted.opacity(0.45))))
                    .frame(width: 5.5, height: 5.5)
            }

            Text("CLEAN RAY")
                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                .tracking(1.0)
                .foregroundColor(CLTheme.ink)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button { DesktopCleanGun.shared.toggle() } label: {
                HStack(spacing: 3) {
                    Image(systemName: "scope").font(.system(size: 9.5, weight: .semibold))
                    Text("PISTOLA").font(.system(size: 9, weight: .semibold, design: .monospaced))
                }
                .frame(width: 58)
            }
            .buttonStyle(CLKeycapButtonStyle(isActive: DesktopCleanGun.shared.aiming, isCompact: true))
            .help("Disparar directamente sobre imagens no Desktop e Finder (⌥⌘K)")

            Button {
                vm.isMuted.toggle()
                if !vm.isMuted { CLSoundEngine.shared.playClick(pitch: 1.0) }
            } label: {
                Image(systemName: vm.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 10))
                    .frame(width: 14)
            }
            .buttonStyle(CLKeycapButtonStyle(isCompact: true))
            .help(vm.isMuted ? "Ligar som do raio" : "Silenciar som do raio")
        }
        .padding(.horizontal, CLTheme.margin)
        .frame(height: 40)
    }

    // MARK: - Chamber (260 pt)

    private var chamberView: some View {
        ZStack {
            CLTheme.chamberGradient

            if vm.sourceURL == nil && vm.currentResult == nil {
                emptyChamber.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                artworkStage
            }

            if isDropTargeted {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(CLTheme.rayAmber, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                    .padding(10)
                    .allowsHitTesting(false)
            }

            if vm.showChamberFlash {
                CLChamberFlash().id(vm.flashID).allowsHitTesting(false)
            }
        }
        .frame(height: 260)
    }

    private var emptyChamber: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isDropTargeted ? CLTheme.rayAmber : CLTheme.hairlineStrong, lineWidth: 1)
                    .frame(width: 78, height: 78)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 26, weight: .light))
                    .foregroundColor(isDropTargeted ? CLTheme.plasmaMint : CLTheme.inkMuted.opacity(0.65))
            }
            .frame(width: 84, height: 84)
            .scaleEffect(isDropTargeted ? 1.06 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: isDropTargeted)

            Text(vm.specLine)
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(CLTheme.inkMuted)
                .frame(height: 14)

            HStack(spacing: 8) {
                Button { DesktopCleanGun.shared.toggle() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "scope").font(.system(size: 9.5, weight: .semibold))
                        Text("Pistola (⌥⌘K)")
                    }
                }
                .buttonStyle(CLKeycapButtonStyle(isActive: DesktopCleanGun.shared.aiming, isCompact: true))

                Button("Escolher…") { vm.openFilePicker() }
                    .buttonStyle(CLKeycapButtonStyle(isCompact: true))

                Button("Colar (⌘V)") { vm.pasteFromClipboard() }
                    .buttonStyle(CLKeycapButtonStyle(isCompact: true))
            }
        }
        .padding(.horizontal, CLTheme.margin)
    }

    private var artworkStage: some View {
        VStack(spacing: 0) {
            ZStack {
                if let img = vm.sourcePreview {
                    let imgView = Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(CLTheme.hairlineStrong, lineWidth: 0.75))
                        .shadow(color: .black.opacity(0.14), radius: 10, y: 4)
                        .padding(14)

                    if let outURL = vm.currentResult?.outputURL {
                        imgView.draggable(outURL)
                    } else {
                        imgView
                    }
                }

                VStack {
                    HStack {
                        if let res = vm.currentResult {
                            Text("\(res.removedAudit.summaryLabel) · .\(res.outputURL.pathExtension.uppercased())")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(Color.black.opacity(0.72)))
                        }
                        Spacer()
                    }
                    Spacer()
                }
                .padding(22)
                .allowsHitTesting(false)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            HStack(spacing: 6) {
                Text(vm.currentResult?.outputURL.lastPathComponent ?? vm.sourceURL?.lastPathComponent ?? "")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(CLTheme.inkSoft)
                    .lineLimit(1).truncationMode(.middle)

                Spacer(minLength: 4)

                Button { vm.copyCurrentToClipboard() } label: { Image(systemName: "doc.on.doc") }
                    .buttonStyle(CLKeycapButtonStyle(isCompact: true))
                    .disabled(vm.currentResult == nil).help("Copiar imagem limpa (⌘C)")

                Button { vm.saveCurrent() } label: {
                    Image(systemName: vm.savedURL != nil ? "checkmark.circle.fill" : "square.and.arrow.down")
                        .foregroundColor(vm.savedURL != nil ? CLTheme.plasmaMint : nil)
                }
                .buttonStyle(CLKeycapButtonStyle(isCompact: true))
                .disabled(vm.currentResult == nil)
                .help(vm.savedURL != nil ? "Guardado · clica para mostrar no Finder" : "Guardar ao lado da original (⌘S) · ⌥-clique Guardar como…")

                Button { vm.clearChamber() } label: { Image(systemName: "xmark") }
                    .buttonStyle(CLKeycapButtonStyle(isCompact: true))
                    .help("Limpar câmara")
            }
            .padding(.horizontal, CLTheme.margin)
            .frame(height: 40)
            .background(CLTheme.chassis.opacity(0.65))
            .overlay(alignment: .top) { hairline }
        }
    }

    // MARK: - Control Bay (120 pt · alinhamento ao píxel do Arsenal)

    private var controlDeck: some View {
        VStack(spacing: 0) {
            Spacer().frame(height: 14)

            // Row 1 (y = 314...346, 32 pt): GPS+EXIF (C1–C2) + DATA (C3–C4)
            HStack(spacing: CLTheme.gutter) {
                Button { vm.toggleStripMetadata() } label: {
                    HStack(spacing: 5) {
                        Text("EXIF")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(vm.stripMetadata ? .white : CLTheme.inkMuted)
                            .padding(.horizontal, 4).padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(vm.stripMetadata ? CLTheme.plasmaMint : CLTheme.recess))
                        Text(vm.stripMetadata ? "GPS+EXIF OFF" : "MANTER")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .tracking(0.3)
                            .foregroundColor(vm.stripMetadata ? CLTheme.ink : CLTheme.inkSoft)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(width: CLTheme.twoColWidth, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(vm.stripMetadata ? CLTheme.card : CLTheme.recess.opacity(0.7)))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(vm.stripMetadata ? CLTheme.ink : CLTheme.hairlineStrong, lineWidth: vm.stripMetadata ? 1.15 : 0.75))
                }
                .buttonStyle(.plain)

                Button { vm.togglePreserveTimestamps() } label: {
                    HStack(spacing: 5) {
                        Text("DATA")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(vm.preserveTimestamps ? .white : CLTheme.inkMuted)
                            .padding(.horizontal, 4).padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 4, style: .continuous).fill(vm.preserveTimestamps ? CLTheme.rayVermilion : CLTheme.recess))
                        Text(vm.preserveTimestamps ? "MANTER DATA" : "DATA ACTUAL")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .tracking(0.3)
                            .foregroundColor(vm.preserveTimestamps ? CLTheme.ink : CLTheme.inkSoft)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .frame(width: CLTheme.twoColWidth, height: 32)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(vm.preserveTimestamps ? CLTheme.card : CLTheme.recess.opacity(0.7)))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(vm.preserveTimestamps ? CLTheme.ink : CLTheme.hairlineStrong, lineWidth: vm.preserveTimestamps ? 1.15 : 0.75))
                }
                .buttonStyle(.plain)
            }

            Spacer().frame(height: 16)

            // Row 2 (y = 362...406, 44 pt): 3 formatos de saída (92 pt × 3 + 12 pt × 2 = 300 pt)
            HStack(spacing: 12) {
                ForEach(CleanFormat.allCases) { fmt in
                    let isSelected = vm.selectedFormat == fmt
                    Button { vm.selectFormat(fmt) } label: {
                        VStack(spacing: 2) {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(isSelected ? CLTheme.rayVermilion : CLTheme.hairlineStrong)
                                    .frame(width: 5, height: 5)
                                Text(fmt.title)
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .tracking(0.6)
                                    .foregroundColor(isSelected ? CLTheme.ink : CLTheme.inkSoft)
                            }
                            Text(fmt.subtitle)
                                .font(.system(size: 8.5, design: .monospaced))
                                .foregroundColor(CLTheme.inkMuted)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isSelected ? CLTheme.card : CLTheme.recess.opacity(0.85)))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(isSelected ? CLTheme.ink : CLTheme.hairlineStrong, lineWidth: isSelected ? 1.25 : 0.75))
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer().frame(height: 14)
        }
        .padding(.horizontal, CLTheme.margin)
        .frame(height: 120)
    }

    // MARK: - Trigger Deck (60 pt)

    private var triggerDeck: some View {
        HStack(spacing: CLTheme.gutter) {
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.statusBanner != nil ? "PRIVACIDADE" : "LIMPAS")
                    .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                    .tracking(0.9)
                    .foregroundColor(CLTheme.inkMuted)
                Text(vm.statusBanner ?? (vm.lifetimeCleaned == 0 ? "Pronto" : "\(vm.lifetimeCleaned) limpas"))
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(CLTheme.ink)
                    .lineLimit(1).truncationMode(.tail)
            }
            .frame(width: CLTheme.twoColWidth, alignment: .leading)

            Button { vm.zapCurrent() } label: {
                HStack(spacing: 5) {
                    Image(systemName: vm.isZapping ? "sparkles" : "bolt.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(vm.isZapping ? "A LIMPAR…" : (vm.currentResult == nil ? "ZAP!" : "LIMPAR"))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(CLZapTriggerButtonStyle())
            .frame(width: CLTheme.twoColWidth)
            .disabled(!vm.canZap)
            .keyboardShortcut(.return, modifiers: .command)
            .help("Limpar metadados e converter (⌘↩)")
        }
        .padding(.horizontal, CLTheme.margin)
        .frame(height: 60)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                var url: URL?
                if let data = item as? Data { url = URL(dataRepresentation: data, relativeTo: nil) }
                else if let u = item as? URL { url = u }
                if let url { Task { @MainActor in vm.loadSourceURL(url, autoFire: true) } }
            }
            return true
        }
        return false
    }
}

private struct CLChamberFlash: View {
    @State private var opacity: Double = 0.36
    var body: some View {
        Rectangle().fill(CLTheme.plasmaMint.opacity(0.35)).opacity(opacity)
            .onAppear { withAnimation(.easeOut(duration: 0.22)) { opacity = 0 } }
    }
}
