import SwiftUI
import AppKit
import UIResourceCore

/// Lets users recover a copy even when Launch Services does not recognize the UTI.
struct ProjectCopyCommands: Commands {
    @Environment(\.newDocument) private var newDocument

    var body: some Commands {
        CommandGroup(after: .newItem) {
            Button("打开工程副本…") { openCopy() }
                .keyboardShortcut("o", modifiers: [.command, .shift])
        }
    }

    @MainActor private func openCopy() {
        let panel = NSOpenPanel()
        panel.title = "打开工程副本"
        panel.prompt = "打开副本"
        panel.message = "选择 .uifstudio 工程。副本将作为新文档打开，保存时另选文件名。"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            guard url.pathExtension.lowercased() == "uifstudio" else { throw ProjectError.invalid }
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            var document = ProjectDocument()
            document.project = try StudioProject(data: data)
            let copy = document
            newDocument(copy)
        } catch {
            let alert = NSAlert()
            alert.messageText = "无法打开工程副本"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }
}
