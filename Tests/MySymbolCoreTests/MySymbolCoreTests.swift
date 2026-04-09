import Foundation
import XCTest
@testable import MySymbolCore

final class MySymbolCoreTests: XCTestCase {
    func testImporterFindsSVGs() throws {
        let importer = SVGImporter()
        let job = try importer.import(urls: [fixtureURL("simple.svg"), fixtureURL("stroked.svg")])
        XCTAssertEqual(job.documents.count, 2)
        XCTAssertTrue(job.documents.allSatisfy(\.analysis.hasVectorContent))
    }

    func testScannerFlagsUnsupportedFeatures() throws {
        let data = try Data(contentsOf: fixtureURL("unsupported.svg"))
        let analysis = SVGFeatureScanner.scan(data: data)
        XCTAssertTrue(analysis.issues.contains(where: { $0.code == "unsupported-element" }))
        XCTAssertTrue(analysis.issues.contains(where: { $0.code == "gradient-discarded" }))
    }

    func testCanonicalizerProducesExportableSymbol() throws {
        let importer = SVGImporter()
        let job = try importer.import(urls: [fixtureURL("simple.svg")])
        let symbol = SymbolCanonicalizer().canonicalize(try XCTUnwrap(job.documents.first))
        XCTAssertTrue(symbol.isExportable)
        XCTAssertNotNil(symbol.renderedSVG)
        XCTAssertTrue(symbol.renderedSVG?.contains("<svg") == true)
    }

    func testPackageExporterWritesExpectedStructure() throws {
        let importer = SVGImporter()
        let job = try importer.import(urls: [fixtureURL("simple.svg"), fixtureURL("unsupported.svg")])
        let symbols = job.documents.map(SymbolCanonicalizer().canonicalize(_:))
        let outputRoot = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: outputRoot, withIntermediateDirectories: true, attributes: nil)

        let result = try PackageExporter().exportResult(
            plan: PackageExportPlan(packageName: "Fixture Symbols", outputDirectory: outputRoot, symbols: symbols)
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: result.packageURL.appendingPathComponent("Package.swift").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.packageURL.appendingPathComponent("Sources/FixtureSymbols/Resources/Symbols.xcassets/Contents.json").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.reportURL.path))

        let report = try GeneratedPackageInspector().inspect(at: result.packageURL)
        XCTAssertEqual(report.packageName, "FixtureSymbols")
        XCTAssertEqual(report.summary.total, 2)
    }

    func testImportedSymbolCatalogMergesAndDeduplicatesBySourcePath() throws {
        let importer = SVGImporter()
        let simpleJob = try importer.import(urls: [fixtureURL("simple.svg")])
        let complexJob = try importer.import(urls: [fixtureURL("unsupported.svg"), fixtureURL("simple.svg")])

        let first = ImportedSymbolCatalog(
            job: simpleJob,
            generatedSymbols: simpleJob.documents.map(SymbolCanonicalizer().canonicalize(_:))
        )
        let second = ImportedSymbolCatalog(
            job: complexJob,
            generatedSymbols: complexJob.documents.map(SymbolCanonicalizer().canonicalize(_:))
        )

        let merged = ImportedSymbolCatalog.merged(existing: first, incoming: second)

        XCTAssertEqual(merged.job.documents.count, 2)
        XCTAssertEqual(Set(merged.job.documents.map(\.sourceName)), ["simple.svg", "unsupported.svg"])
        XCTAssertEqual(merged.generatedSymbols.count, 2)
    }

    func testRedrawPromptIncludesIssueSpecificGuidance() throws {
        let importer = SVGImporter()
        let job = try importer.import(urls: [fixtureURL("unsupported.svg"), fixtureURL("referenced.svg")])
        let renderedPairs = Dictionary(
            uniqueKeysWithValues: job.documents.map { document in
                (document.sourceName, SymbolCanonicalizer().canonicalize(document))
            }
        )
        let unsupported = try XCTUnwrap(job.documents.first(where: { $0.sourceName == "unsupported.svg" }))
        let referenced = try XCTUnwrap(job.documents.first(where: { $0.sourceName == "referenced.svg" }))
        let promptA = AIRedrawPromptBuilder().makePrompt(document: unsupported, symbol: renderedPairs["unsupported.svg"])
        let promptB = AIRedrawPromptBuilder().makePrompt(document: referenced, symbol: renderedPairs["referenced.svg"])

        XCTAssertTrue(promptA.contains("Return only the final SVG markup"))
        XCTAssertTrue(promptA.contains("Convert any text-like meaning into vector icon shapes"))
        XCTAssertTrue(promptA.contains("Flatten all color or gradient treatment into a single solid silhouette"))
        XCTAssertTrue(promptA.contains(unsupported.rawSVG))

        XCTAssertTrue(promptB.contains("Inline all referenced geometry directly into the final paths"))
        XCTAssertTrue(promptB.contains("Do not use `<use>`"))
    }

    private func fixtureURL(_ name: String) -> URL {
        Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures")!
    }
}
