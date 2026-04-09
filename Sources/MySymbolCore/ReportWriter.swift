import Foundation

public struct ReportWriter: Sendable {
    public init() { }

    @discardableResult
    public func write(_ report: ConversionReport, to url: URL) throws -> URL {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(report)
        try data.write(to: url, options: .atomic)
        return url
    }
}
