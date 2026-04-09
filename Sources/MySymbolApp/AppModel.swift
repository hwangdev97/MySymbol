import AppKit
import Combine
import Foundation
import MySymbolCore
import UniformTypeIdentifiers

@MainActor
final class AppModel: ObservableObject {
    enum PreviewMode: String, CaseIterable {
        case generated = "Generated Symbol"
        case original = "Original SVG"
    }

    @Published var job: ImportJob?
    @Published var generatedSymbols: [GeneratedSymbol] = []
    @Published var selectedDocumentID: String?
    @Published var packageName: String = "GeneratedSymbolsPackage"
    @Published var previewMode: PreviewMode = .generated
    @Published var statusMessage: String = "Import SVG files or a folder to begin."
    @Published var lastExportURL: URL?
    @Published var isBusy = false

    private let service = MySymbolService()
    private var catalog: ImportedSymbolCatalog?

    var documents: [SVGDocument] {
        job?.documents ?? []
    }

    var selectedDocument: SVGDocument? {
        guard let selectedDocumentID else { return documents.first }
        return documents.first(where: { $0.id == selectedDocumentID })
    }

    var selectedSymbol: GeneratedSymbol? {
        guard let selectedDocument else { return generatedSymbols.first }
        return generatedSymbols.first(where: { $0.sourceURL == selectedDocument.sourceURL })
    }

    func importFiles() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [UTType(filenameExtension: "svg") ?? .data]
        panel.begin { [weak self] response in
            guard response == .OK else { return }
            self?.beginImport(urls: panel.urls)
        }
    }

    func importFolder() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.canCreateDirectories = false
        panel.begin { [weak self] response in
            guard response == .OK else { return }
            self?.beginImport(urls: panel.urls)
        }
    }

    func exportPackage() {
        guard let job, job.documents.isEmpty == false else {
            statusMessage = "Import at least one SVG before exporting."
            return
        }

        let panel = NSOpenPanel()
        panel.prompt = "Export"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.begin { [weak self] response in
            guard response == .OK, let directory = panel.url else { return }
            self?.beginExport(job: job, outputDirectory: directory)
        }
    }

    func copyIssueSummary() {
        guard let symbol = selectedSymbol else { return }
        let lines = symbol.warnings.map { "[\($0.severity.rawValue.uppercased())] \($0.message)" }
        let body = ([symbol.displayName] + lines).joined(separator: "\n")
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(body, forType: .string)
        statusMessage = "Copied issue summary for \(symbol.displayName)."
    }

    func copyRedrawPrompt() {
        guard let document = selectedDocument else { return }
        let prompt = service.makeRedrawPrompt(document: document, symbol: selectedSymbol)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(prompt, forType: .string)
        statusMessage = "Copied redraw prompt for \(selectedSymbol?.displayName ?? document.sourceName)."
    }

    func openExportDirectory() {
        guard let lastExportURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([lastExportURL])
    }

    private func beginImport(urls: [URL]) {
        isBusy = true
        statusMessage = "Adding \(urls.count) input(s)..."
        Task {
            do {
                let payload = try await Task.detached(priority: .userInitiated) { [service] in
                    let job = try service.analyze(urls: urls)
                    let symbols = service.render(job: job)
                    return ImportedSymbolCatalog(job: job, generatedSymbols: symbols)
                }.value
                self.isBusy = false
                let merged = ImportedSymbolCatalog.merged(existing: self.catalog, incoming: payload)
                let previousSelection = self.selectedDocumentID
                self.catalog = merged
                self.job = merged.job
                self.generatedSymbols = merged.generatedSymbols
                self.selectedDocumentID = self.resolveSelection(
                    previousSelection: previousSelection,
                    incoming: payload.job.documents,
                    merged: merged.job.documents
                )
                self.packageName = NameSanitizer.packageName(from: self.packageName == "GeneratedSymbolsPackage" ? "Generated Symbols Package" : self.packageName)
                let exportable = merged.generatedSymbols.filter(\.isExportable).count
                self.statusMessage = "Added \(payload.job.documents.count) SVG file(s). Total: \(merged.job.documents.count). \(exportable) ready to export."
            } catch {
                self.isBusy = false
                self.statusMessage = error.localizedDescription
            }
        }
    }

    private func beginExport(job: ImportJob, outputDirectory: URL) {
        isBusy = true
        statusMessage = "Exporting package..."
        let packageName = self.packageName
        Task {
            do {
                let export = try await Task.detached(priority: .userInitiated) { [service] in
                    try service.export(job: job, packageName: packageName, outputDirectory: outputDirectory)
                }.value
                self.isBusy = false
                self.lastExportURL = export.packageURL
                self.statusMessage = "Exported \(export.summary.exported) symbol(s) to \(export.packageURL.lastPathComponent)."
            } catch {
                self.isBusy = false
                self.statusMessage = error.localizedDescription
            }
        }
    }

    private func resolveSelection(
        previousSelection: String?,
        incoming: [SVGDocument],
        merged: [SVGDocument]
    ) -> String? {
        if let previousSelection, merged.contains(where: { $0.id == previousSelection }) {
            return previousSelection
        }
        return incoming.first?.id ?? merged.first?.id
    }
}
