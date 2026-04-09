import Foundation

public struct PackageExporter: Sendable {
    public init() { }

    public func export(plan: PackageExportPlan) throws -> URL {
        try exportResult(plan: plan).packageURL
    }

    public func exportResult(plan: PackageExportPlan) throws -> PackageExportResult {
        let packageName = NameSanitizer.packageName(from: plan.packageName)
        let packageRoot = plan.outputDirectory.appendingPathComponent(packageName, isDirectory: true)
        let fileManager = FileManager.default

        if fileManager.fileExists(atPath: packageRoot.path) {
            try fileManager.removeItem(at: packageRoot)
        }

        let targetRoot = packageRoot.appendingPathComponent("Sources/\(packageName)", isDirectory: true)
        let resourcesRoot = targetRoot.appendingPathComponent("Resources", isDirectory: true)
        let assetCatalogRoot = resourcesRoot.appendingPathComponent("Symbols.xcassets", isDirectory: true)
        try fileManager.createDirectory(at: assetCatalogRoot, withIntermediateDirectories: true, attributes: nil)

        let uniqued = uniquedSymbols(plan.symbols)
        let exportable = uniqued.filter(\.isExportable)
        guard !exportable.isEmpty else { throw MySymbolError.noExportableSymbols }

        try writeText(makeGeneratedPackageManifest(packageName: packageName), to: packageRoot.appendingPathComponent("Package.swift"))
        try writeText(makeGeneratedREADME(packageName: packageName), to: packageRoot.appendingPathComponent("README.md"))
        try writeText(makeRootAssetCatalogContentsJSON(), to: assetCatalogRoot.appendingPathComponent("Contents.json"))
        try writeText(makeGeneratedSymbolAPI(packageName: packageName, symbols: exportable, generatedAt: plan.generatedAt), to: targetRoot.appendingPathComponent("\(packageName).swift"))

        for symbol in exportable {
            let symbolFolder = assetCatalogRoot.appendingPathComponent("\(symbol.assetName).symbolset", isDirectory: true)
            try fileManager.createDirectory(at: symbolFolder, withIntermediateDirectories: true, attributes: nil)
            try writeText(makeSymbolSetContentsJSON(filename: "\(symbol.assetName).svg"), to: symbolFolder.appendingPathComponent("Contents.json"))
            try writeText(symbol.renderedSVG ?? "", to: symbolFolder.appendingPathComponent("\(symbol.assetName).svg"))
        }

        let report = makeReport(packageName: packageName, generatedAt: plan.generatedAt, symbols: uniqued)
        let reportURL = resourcesRoot.appendingPathComponent("conversion-report.json")
        _ = try ReportWriter().write(report, to: reportURL)

        return PackageExportResult(packageURL: packageRoot, reportURL: reportURL, summary: report.summary)
    }

    private func uniquedSymbols(_ symbols: [GeneratedSymbol]) -> [GeneratedSymbol] {
        var usedNames = Set<String>()
        return symbols.map { symbol in
            var copy = symbol
            let base = symbol.assetName
            var candidate = base
            var index = 2
            while usedNames.contains(candidate) {
                candidate = "\(base).\(index)"
                index += 1
            }
            usedNames.insert(candidate)
            copy.assetName = candidate
            copy.caseName = NameSanitizer.caseName(from: candidate)
            return copy
        }
    }

    private func makeReport(packageName: String, generatedAt: Date, symbols: [GeneratedSymbol]) -> ConversionReport {
        let exportedCount = symbols.filter(\.isExportable).count
        let summary = ConversionSummary(
            total: symbols.count,
            exported: exportedCount,
            failed: symbols.count - exportedCount,
            warnings: symbols.flatMap(\.warnings).count
        )
        let iso8601 = ISO8601DateFormatter().string(from: generatedAt)
        let reportSymbols = symbols.map { symbol in
            ConversionReportSymbol(
                sourcePath: symbol.sourceURL.path,
                displayName: symbol.displayName,
                assetName: symbol.assetName,
                caseName: symbol.caseName,
                exportable: symbol.isExportable,
                variants: symbol.variants,
                issues: symbol.warnings
            )
        }
        return ConversionReport(
            packageName: packageName,
            generatedAt: iso8601,
            symbols: reportSymbols,
            summary: summary
        )
    }

    private func writeText(_ string: String, to url: URL) throws {
        guard let data = string.data(using: .utf8) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        try data.write(to: url, options: .atomic)
    }

    private func makeGeneratedPackageManifest(packageName: String) -> String {
        """
        // swift-tools-version: 6.0

        import PackageDescription

        let package = Package(
            name: "\(packageName)",
            platforms: [
                .iOS("26.0"),
                .macOS("26.0"),
                .tvOS("26.0"),
                .watchOS("26.0"),
                .visionOS("26.0")
            ],
            products: [
                .library(name: "\(packageName)", targets: ["\(packageName)"])
            ],
            targets: [
                .target(
                    name: "\(packageName)",
                    resources: [
                        .process("Resources")
                    ]
                )
            ]
        )
        """
    }

    private func makeGeneratedREADME(packageName: String) -> String {
        """
        # \(packageName)

        Generated by MySymbol.

        This package bundles custom SF Symbols in `Resources/Symbols.xcassets` and exposes them through the typed `AppSymbol` API.
        """
    }

    private func makeRootAssetCatalogContentsJSON() -> String {
        """
        {
          "info" : {
            "author" : "xcode",
            "version" : 1
          }
        }
        """
    }

    private func makeSymbolSetContentsJSON(filename: String) -> String {
        """
        {
          "info" : {
            "author" : "xcode",
            "version" : 1
          },
          "symbols" : [
            {
              "filename" : "\(filename)",
              "idiom" : "universal"
            }
          ]
        }
        """
    }

    private func makeGeneratedSymbolAPI(packageName: String, symbols: [GeneratedSymbol], generatedAt: Date) -> String {
        let cases = symbols.map { "    case \($0.caseName) = \"\($0.assetName)\"" }.joined(separator: "\n")
        let list = symbols.map { ".\($0.caseName)" }.joined(separator: ", ")
        let iso8601 = ISO8601DateFormatter().string(from: generatedAt)

        return """
        import Foundation
        #if canImport(SwiftUI)
        import SwiftUI
        #endif
        #if canImport(UIKit)
        import UIKit
        #endif
        #if canImport(AppKit)
        import AppKit
        #endif

        public enum AppSymbol: String, CaseIterable, Sendable {
        \(cases)

            public var assetName: String { rawValue }
        }

        public struct SymbolPackageInfo: Sendable {
            public var packageName: String
            public var generatedAt: String
            public var symbols: [AppSymbol]
            public var reportRelativePath: String

            public static let current = SymbolPackageInfo(
                packageName: "\(packageName)",
                generatedAt: "\(iso8601)",
                symbols: [\(list)],
                reportRelativePath: "Resources/conversion-report.json"
            )

            public init(packageName: String, generatedAt: String, symbols: [AppSymbol], reportRelativePath: String) {
                self.packageName = packageName
                self.generatedAt = generatedAt
                self.symbols = symbols
                self.reportRelativePath = reportRelativePath
            }
        }

        #if canImport(SwiftUI)
        public extension Image {
            init(appSymbol: AppSymbol) {
                self.init(appSymbol.assetName, bundle: .module)
            }
        }
        #endif

        #if canImport(UIKit)
        public extension UIImage {
            static func appSymbol(
                _ symbol: AppSymbol,
                configuration: UIImage.SymbolConfiguration? = nil,
                compatibleWith traits: UITraitCollection? = nil
            ) -> UIImage? {
                let image = UIImage(named: symbol.assetName, in: .module, with: traits)
                guard let configuration else { return image }
                return image?.applyingSymbolConfiguration(configuration)
            }
        }
        #endif

        #if canImport(AppKit)
        public extension NSImage {
            static func appSymbol(_ symbol: AppSymbol, configuration: NSImage.SymbolConfiguration? = nil) -> NSImage? {
                let image = Bundle.module.image(forResource: NSImage.Name(symbol.assetName))
                image?.isTemplate = true
                guard let configuration else { return image }
                return image?.withSymbolConfiguration(configuration)
            }
        }
        #endif
        """
    }
}
