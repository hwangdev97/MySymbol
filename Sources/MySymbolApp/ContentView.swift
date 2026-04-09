import MySymbolCore
import SwiftDraw
import SwiftUI

struct ContentView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            topBar
            Divider()
            HSplitView {
                sidebar
                    .frame(minWidth: 250, idealWidth: 280, maxWidth: 340)
                previewPane
                    .frame(minWidth: 420, idealWidth: 520)
                inspectorPane
                    .frame(minWidth: 280, idealWidth: 340, maxWidth: 420)
            }
            Divider()
            statusBar
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button("Add SVGs") { model.importFiles() }
            Button("Add Folder") { model.importFolder() }
            TextField("Package Name", text: $model.packageName)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 260)
            Button("Export Package") { model.exportPackage() }
                .disabled(model.documents.isEmpty || model.isBusy)
            Button("Open Export Folder") { model.openExportDirectory() }
                .disabled(model.lastExportURL == nil)
            Button("Copy Issues") { model.copyIssueSummary() }
                .disabled(model.selectedSymbol == nil)
            Button("Copy Redraw Prompt") { model.copyRedrawPrompt() }
                .disabled(model.selectedDocument == nil)
            Spacer()
            if model.isBusy {
                ProgressView()
                    .controlSize(.small)
            }
        }
        .padding(12)
    }

    private var sidebar: some View {
        List(selection: $model.selectedDocumentID) {
            ForEach(model.documents) { document in
                SidebarRow(
                    document: document,
                    symbol: model.generatedSymbols.first(where: { $0.sourceURL == document.sourceURL })
                )
                .tag(document.id)
            }
        }
        .listStyle(.sidebar)
    }

    private var previewPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if let symbol = model.selectedSymbol {
                    Text(symbol.displayName)
                        .font(.title2)
                        .fontWeight(.semibold)
                } else {
                    Text("Preview")
                        .font(.title2)
                        .fontWeight(.semibold)
                }
                Spacer()
                Picker("Preview", selection: $model.previewMode) {
                    ForEach(AppModel.PreviewMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 280)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 24)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.95, green: 0.96, blue: 0.93),
                                Color(red: 0.90, green: 0.93, blue: 0.97)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                previewContent
                    .padding(40)
            }
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(Color.black.opacity(0.08), lineWidth: 1)
            )
        }
        .padding(20)
    }

    @ViewBuilder
    private var previewContent: some View {
        if let document = model.selectedDocument, let symbol = model.selectedSymbol {
            switch model.previewMode {
            case .original:
                SVGPreview(svgXML: document.rawSVG, fallbackTitle: "Original SVG")
            case .generated:
                SVGPreview(svgXML: symbol.renderedSVG, fallbackTitle: symbol.isExportable ? "Generated Symbol" : "Generation Failed")
            }
        } else {
            ContentUnavailableView("No Selection", systemImage: "square.dashed")
        }
    }

    private var inspectorPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let document = model.selectedDocument, let symbol = model.selectedSymbol {
                    Group {
                        Text("Metadata")
                            .font(.headline)
                        InspectorField(label: "Source", value: document.sourceName)
                        InspectorField(label: "Asset", value: symbol.assetName)
                        InspectorField(label: "Enum Case", value: symbol.caseName)
                        InspectorField(label: "Status", value: symbol.isExportable ? "Ready" : "Failed")
                        if let canvas = document.analysis.canvasSize {
                            InspectorField(label: "Canvas", value: "\(Int(canvas.width)) x \(Int(canvas.height))")
                        }
                    }

                    Divider()

                    Text("AI Redraw")
                        .font(.headline)
                    Text("Use the prompt generator when the source SVG relies on references, strokes, gradients, text, or other structures that are fragile in a custom SF Symbol workflow.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button("Copy Redraw Prompt") {
                        model.copyRedrawPrompt()
                    }

                    Divider()

                    Text("Issues")
                        .font(.headline)

                    if symbol.warnings.isEmpty {
                        Text("No issues detected.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(symbol.warnings) { issue in
                            IssueCard(issue: issue)
                        }
                    }
                } else {
                    ContentUnavailableView("No Symbol Selected", systemImage: "tray")
                }
            }
            .padding(20)
        }
        .background(Color.white.opacity(0.001))
    }

    private var statusBar: some View {
        HStack {
            Text(model.statusMessage)
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

private struct SidebarRow: View {
    let document: SVGDocument
    let symbol: GeneratedSymbol?

    var body: some View {
        HStack(spacing: 10) {
            statusDot
            VStack(alignment: .leading, spacing: 2) {
                Text(document.sourceName)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Text(symbol?.assetName ?? document.suggestedAssetName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }

    private var statusDot: some View {
        Circle()
            .fill((symbol?.isExportable ?? false) ? Color.green : Color.orange)
            .frame(width: 10, height: 10)
    }
}

private struct SVGPreview: View {
    let svgXML: String?
    let fallbackTitle: String

    var body: some View {
        if let svgXML, let svg = SVG(xml: svgXML) {
            SVGView(svg: svg)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView(fallbackTitle, systemImage: "exclamationmark.triangle")
        }
    }
}

private struct InspectorField: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .textSelection(.enabled)
        }
    }
}

private struct IssueCard: View {
    let issue: ConversionIssue

    private var tint: Color {
        switch issue.severity {
        case .error: return Color.red
        case .warning: return Color.orange
        case .info: return Color.blue
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(issue.severity.rawValue.uppercased())
                    .font(.caption)
                    .fontWeight(.bold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.12))
                    .foregroundStyle(tint)
                    .clipShape(Capsule())
                if issue.autoFixed {
                    Text("Auto-fixed")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            Text(issue.message)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
