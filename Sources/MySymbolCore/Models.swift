import Foundation

public struct SVGCanvasSize: Codable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public var aspectRatio: Double {
        guard height != 0 else { return 0 }
        return width / height
    }
}

public struct ConversionIssue: Codable, Hashable, Identifiable, Sendable {
    public enum Severity: String, Codable, Sendable {
        case info
        case warning
        case error
    }

    public var id: String {
        [severity.rawValue, code, sourceElementID ?? "-", message].joined(separator: "::")
    }

    public var severity: Severity
    public var code: String
    public var message: String
    public var sourceElementID: String?
    public var autoFixed: Bool

    public init(
        severity: Severity,
        code: String,
        message: String,
        sourceElementID: String? = nil,
        autoFixed: Bool = false
    ) {
        self.severity = severity
        self.code = code
        self.message = message
        self.sourceElementID = sourceElementID
        self.autoFixed = autoFixed
    }
}

public struct SVGAnalysis: Codable, Hashable, Sendable {
    public var canvasSize: SVGCanvasSize?
    public var elementCounts: [String: Int]
    public var issues: [ConversionIssue]
    public var hasVectorContent: Bool

    public init(
        canvasSize: SVGCanvasSize?,
        elementCounts: [String: Int],
        issues: [ConversionIssue],
        hasVectorContent: Bool
    ) {
        self.canvasSize = canvasSize
        self.elementCounts = elementCounts
        self.issues = issues
        self.hasVectorContent = hasVectorContent
    }
}

public struct SVGDocument: Identifiable, Hashable, Sendable {
    public var id: String { sourceURL.path }
    public var sourceURL: URL
    public var sourceName: String
    public var suggestedAssetName: String
    public var rawSVG: String
    public var analysis: SVGAnalysis

    public init(
        sourceURL: URL,
        sourceName: String,
        suggestedAssetName: String,
        rawSVG: String,
        analysis: SVGAnalysis
    ) {
        self.sourceURL = sourceURL
        self.sourceName = sourceName
        self.suggestedAssetName = suggestedAssetName
        self.rawSVG = rawSVG
        self.analysis = analysis
    }
}

public struct ImportJob: Sendable {
    public var createdAt: Date
    public var inputURLs: [URL]
    public var documents: [SVGDocument]

    public init(createdAt: Date = .now, inputURLs: [URL], documents: [SVGDocument]) {
        self.createdAt = createdAt
        self.inputURLs = inputURLs
        self.documents = documents
    }
}

public struct SymbolVariant: Codable, Hashable, Sendable {
    public enum Role: String, Codable, Sendable {
        case regular
        case ultralight
        case black
    }

    public var role: Role
    public var filename: String

    public init(role: Role, filename: String) {
        self.role = role
        self.filename = filename
    }
}

public struct GeneratedSymbol: Hashable, Sendable {
    public var sourceURL: URL
    public var displayName: String
    public var assetName: String
    public var caseName: String
    public var renderedSVG: String?
    public var variants: [SymbolVariant]
    public var warnings: [ConversionIssue]
    public var isExportable: Bool

    public init(
        sourceURL: URL,
        displayName: String,
        assetName: String,
        caseName: String,
        renderedSVG: String?,
        variants: [SymbolVariant],
        warnings: [ConversionIssue],
        isExportable: Bool
    ) {
        self.sourceURL = sourceURL
        self.displayName = displayName
        self.assetName = assetName
        self.caseName = caseName
        self.renderedSVG = renderedSVG
        self.variants = variants
        self.warnings = warnings
        self.isExportable = isExportable
    }
}

public struct PackageExportPlan: Sendable {
    public var packageName: String
    public var outputDirectory: URL
    public var generatedAt: Date
    public var symbols: [GeneratedSymbol]

    public init(
        packageName: String,
        outputDirectory: URL,
        generatedAt: Date = .now,
        symbols: [GeneratedSymbol]
    ) {
        self.packageName = packageName
        self.outputDirectory = outputDirectory
        self.generatedAt = generatedAt
        self.symbols = symbols
    }
}

public struct PackageExportResult: Sendable {
    public var packageURL: URL
    public var reportURL: URL
    public var summary: ConversionSummary

    public init(packageURL: URL, reportURL: URL, summary: ConversionSummary) {
        self.packageURL = packageURL
        self.reportURL = reportURL
        self.summary = summary
    }
}

public struct ConversionSummary: Codable, Hashable, Sendable {
    public var total: Int
    public var exported: Int
    public var failed: Int
    public var warnings: Int

    public init(total: Int, exported: Int, failed: Int, warnings: Int) {
        self.total = total
        self.exported = exported
        self.failed = failed
        self.warnings = warnings
    }
}

public struct ConversionReportSymbol: Codable, Hashable, Sendable {
    public var sourcePath: String
    public var displayName: String
    public var assetName: String
    public var caseName: String
    public var exportable: Bool
    public var variants: [SymbolVariant]
    public var issues: [ConversionIssue]

    public init(
        sourcePath: String,
        displayName: String,
        assetName: String,
        caseName: String,
        exportable: Bool,
        variants: [SymbolVariant],
        issues: [ConversionIssue]
    ) {
        self.sourcePath = sourcePath
        self.displayName = displayName
        self.assetName = assetName
        self.caseName = caseName
        self.exportable = exportable
        self.variants = variants
        self.issues = issues
    }
}

public struct ConversionReport: Codable, Hashable, Sendable {
    public var packageName: String
    public var generatedAt: String
    public var symbols: [ConversionReportSymbol]
    public var summary: ConversionSummary

    public init(
        packageName: String,
        generatedAt: String,
        symbols: [ConversionReportSymbol],
        summary: ConversionSummary
    ) {
        self.packageName = packageName
        self.generatedAt = generatedAt
        self.symbols = symbols
        self.summary = summary
    }
}

public enum MySymbolError: LocalizedError, Sendable {
    case noSVGFound
    case noExportableSymbols
    case packageNotFound(URL)
    case missingReport(URL)
    case unreadableSVG(URL)

    public var errorDescription: String? {
        switch self {
        case .noSVGFound:
            return "No SVG files were found in the provided input."
        case .noExportableSymbols:
            return "No exportable symbols were produced."
        case .packageNotFound(let url):
            return "Package directory not found at \(url.path)."
        case .missingReport(let url):
            return "Could not locate conversion-report.json under \(url.path)."
        case .unreadableSVG(let url):
            return "Unable to read SVG file at \(url.path)."
        }
    }
}
