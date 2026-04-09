import Foundation
import MySymbolCore

struct CLI {
    private let service = MySymbolService()

    enum Command {
        case analyze(inputs: [URL])
        case export(inputs: [URL], packageName: String, outputDirectory: URL)
        case inspectPackage(URL)
        case help
    }

    func run(arguments: [String]) -> Int32 {
        do {
            let command = try parse(arguments: arguments)
            switch command {
            case .help:
                print(Self.usage)
                return 0
            case .analyze(let inputs):
                let job = try service.analyze(urls: inputs)
                let symbols = service.render(job: job)
                return printAnalysis(documents: job.documents, symbols: symbols)
            case .export(let inputs, let packageName, let outputDirectory):
                let result = try service.export(urls: inputs, packageName: packageName, outputDirectory: outputDirectory)
                print("Exported package: \(result.packageURL.path)")
                print("Report: \(result.reportURL.path)")
                print("Summary: exported \(result.summary.exported)/\(result.summary.total), failed \(result.summary.failed), warnings \(result.summary.warnings)")
                return result.summary.failed > 0 ? 1 : 0
            case .inspectPackage(let packageURL):
                let report = try service.inspector.inspect(at: packageURL)
                print("Package: \(report.packageName)")
                print("Generated at: \(report.generatedAt)")
                print("Summary: exported \(report.summary.exported)/\(report.summary.total), failed \(report.summary.failed), warnings \(report.summary.warnings)")
                for symbol in report.symbols {
                    let status = symbol.exportable ? "ok" : "failed"
                    print("- \(symbol.assetName) [\(status)]")
                    for issue in symbol.issues {
                        print("  \(issue.severity.rawValue.uppercased()): \(issue.message)")
                    }
                }
                return report.summary.failed > 0 ? 1 : 0
            }
        } catch {
            fputs("error: \(error.localizedDescription)\n", stderr)
            fputs("\n\(Self.usage)\n", stderr)
            return error is MySymbolError ? 2 : 64
        }
    }

    private func printAnalysis(documents: [SVGDocument], symbols: [GeneratedSymbol]) -> Int32 {
        var failures = 0
        for (document, symbol) in zip(documents, symbols) {
            let status = symbol.isExportable ? "exportable" : "failed"
            print("\(document.sourceName): \(status) -> \(symbol.assetName)")
            for issue in symbol.warnings {
                print("  \(issue.severity.rawValue.uppercased()): \(issue.message)")
            }
            if symbol.isExportable == false {
                failures += 1
            }
        }
        return failures > 0 ? 1 : 0
    }

    private func parse(arguments: [String]) throws -> Command {
        guard let subcommand = arguments.first else { return .help }
        switch subcommand {
        case "help", "--help", "-h":
            return .help
        case "analyze":
            let inputs = try parseInputs(Array(arguments.dropFirst()))
            return .analyze(inputs: inputs)
        case "inspect-package":
            guard arguments.count == 2 else { throw CLIError.invalidArguments("inspect-package expects exactly one package directory.") }
            return .inspectPackage(resolvePath(arguments[1]))
        case "export":
            return try parseExport(Array(arguments.dropFirst()))
        default:
            throw CLIError.invalidArguments("Unknown command '\(subcommand)'.")
        }
    }

    private func parseExport(_ arguments: [String]) throws -> Command {
        var rawInputs: [String] = []
        var packageName: String?
        var outputDirectory: String?

        var index = 0
        while index < arguments.count {
            let argument = arguments[index]
            switch argument {
            case "--name":
                index += 1
                guard index < arguments.count else { throw CLIError.invalidArguments("Missing value for --name.") }
                packageName = arguments[index]
            case "--output":
                index += 1
                guard index < arguments.count else { throw CLIError.invalidArguments("Missing value for --output.") }
                outputDirectory = arguments[index]
            default:
                rawInputs.append(argument)
            }
            index += 1
        }

        guard let packageName else { throw CLIError.invalidArguments("export requires --name <PackageName>.") }
        guard let outputDirectory else { throw CLIError.invalidArguments("export requires --output <directory>.") }
        let inputs = try parseInputs(rawInputs)
        return .export(inputs: inputs, packageName: packageName, outputDirectory: resolvePath(outputDirectory))
    }

    private func parseInputs(_ arguments: [String]) throws -> [URL] {
        guard !arguments.isEmpty else { throw CLIError.invalidArguments("At least one SVG file or directory is required.") }
        return arguments.map(resolvePath)
    }

    private func resolvePath(_ string: String) -> URL {
        URL(fileURLWithPath: string, relativeTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)).standardizedFileURL
    }

    enum CLIError: LocalizedError {
        case invalidArguments(String)

        var errorDescription: String? {
            switch self {
            case .invalidArguments(let message):
                return message
            }
        }
    }

    static let usage = """
    MySymbol CLI

    Usage:
      mysymbol analyze <svg-or-directory> [more inputs...]
      mysymbol export <svg-or-directory> [more inputs...] --name <PackageName> --output <directory>
      mysymbol inspect-package <package-directory>
    """
}
