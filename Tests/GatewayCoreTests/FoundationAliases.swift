// Без Xcode оверлей _Testing_Foundation недоступен, поэтому Foundation и Testing
// не импортируются в одном файле: нужные тестам типы пробрасываем отсюда.
import Foundation

typealias Date = Foundation.Date
typealias Data = Foundation.Data
typealias URL = Foundation.URL
typealias UUID = Foundation.UUID
typealias FileManager = Foundation.FileManager
typealias JSONEncoder = Foundation.JSONEncoder
typealias JSONDecoder = Foundation.JSONDecoder

func readText(_ url: URL) throws -> String { try String(contentsOf: url, encoding: .utf8) }
