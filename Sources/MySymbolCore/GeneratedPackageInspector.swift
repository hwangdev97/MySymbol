import Foundation

public struct GeneratedPackageInspector: Sendable {
    public init() { }

    public func inspect(at packageURL: URL) throws -> ConversionReport {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: packageURL.path) else {
            throw MySymbolError.packageNotFound(packageURL)
        }

        let enumerator = fileManager.enumerator(
            at: packageURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )

        while let next = enumerator?.nextObject() as? URL {
            if next.lastPathComponent == "conversion-report.json" {
                let data = try Data(contentsOf: next)
                return try JSONDecoder().decode(ConversionReport.self, from: data)
            }
        }

        throw MySymbolError.missingReport(packageURL)
    }
}
