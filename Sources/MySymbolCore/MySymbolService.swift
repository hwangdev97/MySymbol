import Foundation

public struct MySymbolService: Sendable {
    public var importer: SVGImporter
    public var canonicalizer: SymbolCanonicalizer
    public var exporter: PackageExporter
    public var inspector: GeneratedPackageInspector
    public var promptBuilder: AIRedrawPromptBuilder

    public init(
        importer: SVGImporter = SVGImporter(),
        canonicalizer: SymbolCanonicalizer = SymbolCanonicalizer(),
        exporter: PackageExporter = PackageExporter(),
        inspector: GeneratedPackageInspector = GeneratedPackageInspector(),
        promptBuilder: AIRedrawPromptBuilder = AIRedrawPromptBuilder()
    ) {
        self.importer = importer
        self.canonicalizer = canonicalizer
        self.exporter = exporter
        self.inspector = inspector
        self.promptBuilder = promptBuilder
    }

    public func analyze(urls: [URL]) throws -> ImportJob {
        try importer.import(urls: urls)
    }

    public func render(job: ImportJob) -> [GeneratedSymbol] {
        job.documents.map(canonicalizer.canonicalize(_:))
    }

    public func export(job: ImportJob, packageName: String, outputDirectory: URL) throws -> PackageExportResult {
        let generated = render(job: job)
        let plan = PackageExportPlan(
            packageName: packageName,
            outputDirectory: outputDirectory,
            symbols: generated
        )
        return try exporter.exportResult(plan: plan)
    }

    public func export(urls: [URL], packageName: String, outputDirectory: URL) throws -> PackageExportResult {
        let job = try analyze(urls: urls)
        return try export(job: job, packageName: packageName, outputDirectory: outputDirectory)
    }

    public func makeRedrawPrompt(document: SVGDocument, symbol: GeneratedSymbol?) -> String {
        promptBuilder.makePrompt(document: document, symbol: symbol)
    }
}
