import Foundation
import MySymbolCore
import Darwin

let cli = CLI()
let arguments = Array(Swift.CommandLine.arguments.dropFirst())
let exitCode = cli.run(arguments: arguments)
Darwin.exit(exitCode)
