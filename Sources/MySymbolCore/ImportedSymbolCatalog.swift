import Foundation

public struct ImportedSymbolCatalog: Sendable {
    public var job: ImportJob
    public var generatedSymbols: [GeneratedSymbol]

    public init(job: ImportJob, generatedSymbols: [GeneratedSymbol]) {
        self.job = job
        self.generatedSymbols = generatedSymbols
    }

    public static func merged(
        existing: ImportedSymbolCatalog?,
        incoming: ImportedSymbolCatalog
    ) -> ImportedSymbolCatalog {
        guard let existing else { return incoming }

        var mergedDocumentByPath: [String: SVGDocument] = [:]
        var orderedPaths: [String] = []

        func upsert(_ document: SVGDocument) {
            let key = document.sourceURL.standardizedFileURL.path
            if mergedDocumentByPath[key] == nil {
                orderedPaths.append(key)
            }
            mergedDocumentByPath[key] = document
        }

        existing.job.documents.forEach(upsert)
        incoming.job.documents.forEach(upsert)

        let mergedDocuments = orderedPaths.compactMap { mergedDocumentByPath[$0] }
        let mergedInputURLs = Array(
            Set(existing.job.inputURLs.map(\.standardizedFileURL) + incoming.job.inputURLs.map(\.standardizedFileURL))
        ).sorted { lhs, rhs in
            lhs.path.localizedStandardCompare(rhs.path) == .orderedAscending
        }

        var mergedSymbolByPath: [String: GeneratedSymbol] = [:]

        func upsert(_ symbol: GeneratedSymbol) {
            mergedSymbolByPath[symbol.sourceURL.standardizedFileURL.path] = symbol
        }

        existing.generatedSymbols.forEach(upsert)
        incoming.generatedSymbols.forEach(upsert)

        let mergedSymbols = mergedDocuments.compactMap { document in
            mergedSymbolByPath[document.sourceURL.standardizedFileURL.path]
        }

        let mergedJob = ImportJob(
            createdAt: existing.job.createdAt,
            inputURLs: mergedInputURLs,
            documents: mergedDocuments
        )

        return ImportedSymbolCatalog(job: mergedJob, generatedSymbols: mergedSymbols)
    }
}
