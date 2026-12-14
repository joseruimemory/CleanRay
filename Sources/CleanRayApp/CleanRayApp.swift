import AppKit
import CleanRayCore
import SwiftUI

@main
struct CleanRayApp: App {
    @NSApplicationDelegateAdaptor(CleanRayDelegate.self) private var delegate
    @State private var vm = CleanRayViewModel()

    var body: some Scene {
        Window("Clean Ray", id: "main") {
            CleanRayView(vm: vm)
                .onAppear {
                    DesktopCleanGun.shared.viewModel = vm
                    DesktopCleanGun.shared.registerHotKey()
                    CLDockIcon.showOpen()
                    if let window = NSApp.windows.first(where: { $0.canBecomeMain }) {
                        window.titlebarAppearsTransparent = true
                        window.titleVisibility = .hidden
                        window.styleMask.insert(.fullSizeContentView)
                        window.backgroundColor = CLTheme.nsChassis
                        window.isMovableByWindowBackground = true
                    }
                }
        }
        .windowResizability(.contentSize)
        .defaultSize(width: CLTheme.windowWidth, height: CLTheme.windowHeight)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Escolher Imagem…") { vm.openFilePicker() }
                    .keyboardShortcut("o", modifiers: .command)
                Divider()
                Button(vm.savedURL != nil ? "Mostrar no Finder" : "Guardar ao Lado da Original") { vm.saveCurrent() }
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(vm.currentResult == nil)
                Button("Guardar Como…") { vm.saveCurrentAs() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                    .disabled(vm.currentResult == nil)
            }
            CommandGroup(replacing: .pasteboard) {
                Button("Colar Imagem") { vm.pasteFromClipboard() }
                    .keyboardShortcut("v", modifiers: .command)
                Button("Copiar Imagem Limpa") { vm.copyCurrentToClipboard() }
                    .keyboardShortcut("c", modifiers: .command)
                    .disabled(vm.currentResult == nil)
            }
            CommandMenu("Pistola") {
                Button(DesktopCleanGun.shared.aiming ? "Pousar Pistola" : "Pegar na Pistola") {
                    DesktopCleanGun.shared.toggle()
                }
                .keyboardShortcut("k", modifiers: [.option, .command])
                Divider()
                ForEach(CleanFormat.allCases) { fmt in
                    Button("\(fmt.title) · \(fmt.subtitle)") { vm.selectFormat(fmt) }
                }
            }
            CommandMenu("Dev") {
                Button(CLGridDebug.shared.isVisible ? "Esconder Grelha" : "Mostrar Grelha") {
                    CLGridDebug.shared.isVisible.toggle()
                }
                .keyboardShortcut("g", modifiers: [.option, .command])
            }
        }
    }
}

final class CleanRayDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) { NSApp.setActivationPolicy(.regular) }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
