import Foundation
import KulvarModel
import KulvarStats
import MCP

/// A tool's arguments, with complaints a model can act on.
struct Arguments {
    var values: [String: Value]

    func string(_ name: String) -> String? { values[name]?.stringValue }

    func integer(_ name: String, default value: Int, in range: ClosedRange<Int>) throws -> Int {
        guard let given = values[name], given != .null else { return value }
        // The view sends every argument as text.
        guard let number = given.numberValue.flatMap({ Int(exactly: $0) }) ?? given.stringValue.flatMap({ Int($0) }),
            range.contains(number)
        else { throw Refusal("\(name) must be a whole number from \(range.lowerBound) to \(range.upperBound).") }
        return number
    }

    func id() throws -> Int64 {
        guard let id = values["id"]?.intValue.map(Int64.init) ?? string("id").flatMap(Int64.init) else {
            throw Refusal("id must be an activity's number, as list_activities gives it.")
        }
        return id
    }

    func choice<Choice: RawRepresentable & CaseIterable>(_ name: String, _: Choice.Type) throws -> Choice?
    where Choice.RawValue == String {
        guard let given = values[name], given != .null else { return nil }
        guard let choice = given.stringValue.flatMap(Choice.init) else {
            throw Refusal("\(name) must be one of: \(Choice.allCases.map(\.rawValue).joined(separator: ", ")).")
        }
        return choice
    }

    /// A day as 2026-12-29, in training time.
    func day(_ name: String) throws -> Date? {
        guard let given = values[name], given != .null else { return nil }
        guard let text = given.stringValue,
            let date = try? Date(text, strategy: Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day())
        else { throw Refusal("\(name) must be a date such as 2026-12-29.") }
        return date
    }
}

/// Short ways to write JSON Schema.
enum Schema {
    static func object(_ properties: [String: Value], required: [String] = []) -> Value {
        [
            "type": "object", "properties": .object(properties), "required": .array(required.map { .string($0) }),
            "additionalProperties": false,
        ]
    }

    static func choice<Choice: RawRepresentable & CaseIterable>(_: Choice.Type, _ description: String) -> Value
    where Choice.RawValue == String {
        [
            "type": "string", "enum": .array(Choice.allCases.map { .string($0.rawValue) }),
            "description": .string(description),
        ]
    }

    static func day(_ description: String) -> Value {
        ["type": "string", "format": "date", "description": .string(description)]
    }

    static func integer(_ range: ClosedRange<Int>, _ description: String) -> Value {
        [
            "type": "integer", "minimum": .int(range.lowerBound), "maximum": .int(range.upperBound),
            "description": .string(description),
        ]
    }

    static func text(_ description: String) -> Value { ["type": "string", "description": .string(description)] }
}
