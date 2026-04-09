import Foundation
@preconcurrency import SwiftDraw
import Darwin

public struct SymbolCanonicalizer: @unchecked Sendable {
    public var sizeCategory: SFSymbolRenderer.SizeCategory
    public var precision: Int
    public var options: SVG.Options

    public init(
        sizeCategory: SFSymbolRenderer.SizeCategory = .medium,
        precision: Int = 3,
        options: SVG.Options = [.hideUnsupportedFilters]
    ) {
        self.sizeCategory = sizeCategory
        self.precision = precision
        self.options = options
    }

    public func canonicalize(_ document: SVGDocument) -> GeneratedSymbol {
        var issues = document.analysis.issues
        let assetName = NameSanitizer.assetName(from: document.suggestedAssetName)
        let caseName = NameSanitizer.caseName(from: assetName)
        let displayName = NameSanitizer.displayName(from: assetName)

        guard document.analysis.hasVectorContent else {
            return GeneratedSymbol(
                sourceURL: document.sourceURL,
                displayName: displayName,
                assetName: assetName,
                caseName: caseName,
                renderedSVG: nil,
                variants: [],
                warnings: issues,
                isExportable: false
            )
        }

        let renderer = SFSymbolRenderer(
            size: sizeCategory,
            options: options,
            insets: SwiftDraw.CommandLine.Insets(),
            insetsUltralight: SwiftDraw.CommandLine.Insets(),
            insetsBlack: SwiftDraw.CommandLine.Insets(),
            precision: precision,
            isLegacyInsets: false
        )

        do {
            let symbolSVG = try silenceStandardOutput {
                try renderer.render(regular: document.sourceURL, ultralight: nil, black: nil)
            }
            issues.append(contentsOf: qualityHeuristics(for: document.analysis))

            return GeneratedSymbol(
                sourceURL: document.sourceURL,
                displayName: displayName,
                assetName: assetName,
                caseName: caseName,
                renderedSVG: symbolSVG,
                variants: [
                    SymbolVariant(role: .regular, filename: "\(assetName).svg"),
                    SymbolVariant(role: .ultralight, filename: "\(assetName).svg"),
                    SymbolVariant(role: .black, filename: "\(assetName).svg")
                ],
                warnings: deduplicated(issues),
                isExportable: true
            )
        } catch {
            issues.append(
                ConversionIssue(
                    severity: .error,
                    code: "render-failed",
                    message: error.localizedDescription,
                    sourceElementID: nil,
                    autoFixed: false
                )
            )
            return GeneratedSymbol(
                sourceURL: document.sourceURL,
                displayName: displayName,
                assetName: assetName,
                caseName: caseName,
                renderedSVG: nil,
                variants: [],
                warnings: deduplicated(issues),
                isExportable: false
            )
        }
    }

    private func qualityHeuristics(for analysis: SVGAnalysis) -> [ConversionIssue] {
        guard let canvas = analysis.canvasSize else { return [] }
        var issues: [ConversionIssue] = []
        if canvas.width > canvas.height * 1.6 || canvas.height > canvas.width * 1.6 {
            issues.append(
                ConversionIssue(
                    severity: .warning,
                    code: "alignment-review",
                    message: "The generated symbol may need manual alignment review because the source canvas is strongly directional.",
                    autoFixed: false
                )
            )
        }
        if (analysis.elementCounts["path"] ?? 0) > 64 {
            issues.append(
                ConversionIssue(
                    severity: .warning,
                    code: "dense-paths",
                    message: "The source contains many paths; small text sizes should be checked after export.",
                    autoFixed: false
                )
            )
        }
        return issues
    }

    private func deduplicated(_ issues: [ConversionIssue]) -> [ConversionIssue] {
        var seen = Set<ConversionIssue>()
        return issues
            .filter { seen.insert($0).inserted }
            .sorted { lhs, rhs in
                if lhs.severity == rhs.severity {
                    return lhs.message < rhs.message
                }
                return severityRank(lhs.severity) > severityRank(rhs.severity)
            }
    }

    private func severityRank(_ severity: ConversionIssue.Severity) -> Int {
        switch severity {
        case .error: return 3
        case .warning: return 2
        case .info: return 1
        }
    }

    private func silenceStandardOutput<T>(_ body: () throws -> T) rethrows -> T {
        fflush(stdout)
        let original = dup(STDOUT_FILENO)
        let nullDescriptor = open("/dev/null", O_WRONLY)

        guard original != -1, nullDescriptor != -1 else {
            if original != -1 { close(original) }
            if nullDescriptor != -1 { close(nullDescriptor) }
            return try body()
        }

        dup2(nullDescriptor, STDOUT_FILENO)
        close(nullDescriptor)

        defer {
            fflush(stdout)
            dup2(original, STDOUT_FILENO)
            close(original)
        }

        return try body()
    }
}
