import Foundation

// Один и тот же файл программы работает и как значок в строке меню, и как команда rugw.
if let exitCode = CLI.runIfCommand(Array(CommandLine.arguments.dropFirst())) {
    exit(exitCode)
}
GatewayApp.main()
