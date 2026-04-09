import Foundation

public struct SVGImporter: Sendable {
    public init() { }

    public func `import`(urls: [URL]) throws -> ImportJob {
        let discovered = try Self.discoverSVGs(from: urls)
        guard !discovered.isEmpty else { throw MySymbolError.noSVGFound }

        let documents = try discovered.map { url in
            let data = try Data(contentsOf: url)
            guard let rawSVG = String(data: data, encoding: .utf8) else {
                throw MySymbolError.unreadableSVG(url)
            }
            let analysis = SVGFeatureScanner.scan(data: data)
            let suggestedAssetName = NameSanitizer.assetName(from: url.deletingPathExtension().lastPathComponent)
            return SVGDocument(
                sourceURL: url,
                sourceName: url.lastPathComponent,
                suggestedAssetName: suggestedAssetName,
                rawSVG: rawSVG,
                analysis: analysis
            )
        }

        return ImportJob(inputURLs: urls, documents: documents)
    }

    private static func discoverSVGs(from urls: [URL]) throws -> [URL] {
        let fileManager = FileManager.default
        var results = Set<URL>()

        for input in urls {
            var isDirectory: ObjCBool = false
            guard fileManager.fileExists(atPath: input.path, isDirectory: &isDirectory) else { continue }
            if isDirectory.boolValue {
                let enumerator = fileManager.enumerator(
                    at: input,
                    includingPropertiesForKeys: [.isRegularFileKey],
                    options: [.skipsHiddenFiles]
                )
                while let next = enumerator?.nextObject() as? URL {
                    if next.pathExtension.lowercased() == "svg" {
                        results.insert(next.standardizedFileURL)
                    }
                }
            } else if input.pathExtension.lowercased() == "svg" {
                results.insert(input.standardizedFileURL)
            }
        }

        return results.sorted { lhs, rhs in
            lhs.lastPathComponent.localizedStandardCompare(rhs.lastPathComponent) == .orderedAscending
        }
    }
}
