//
//  ResponseFormat.swift
//  OpenRouterKit
//
//  The `response_format` field of a chat request.
//

import Foundation

/// The format a model must answer in, sent as `response_format`.
///
/// Build one with the static members rather than a raw type string:
///
/// ```swift
/// let format: ResponseFormat = .jsonSchema(
///     name: "weather",
///     schema: .object([
///         "type": .string("object"),
///         "properties": .object([
///             "location": .object(["type": .string("string")]),
///             "temperature": .object(["type": .string("number")])
///         ]),
///         "required": .array([.string("location"), .string("temperature")]),
///         "additionalProperties": .bool(false)
///     ]),
///     strict: true
/// )
/// ```
///
/// Support is decided per provider endpoint, so a model that lists structured outputs can still be
/// served by an endpoint that ignores the schema. Set `ProviderPreferences(requireParameters: true)`
/// to route only to endpoints that honor it.
public struct ResponseFormat: Codable, Sendable, Equatable {
    /// The format type: `text`, `json_object`, `json_schema`, `grammar` or `python`.
    public let type: String

    /// The schema the reply must match. Present only when `type` is `json_schema`.
    public let jsonSchema: JSONSchema?

    /// The grammar the reply must match. Present only when `type` is `grammar`.
    public let grammar: String?

    enum CodingKeys: String, CodingKey {
        case type
        case jsonSchema = "json_schema"
        case grammar
    }

    /// Creates a response format from a raw type string.
    ///
    /// Prefer `.text`, `.jsonObject`, `.jsonSchema(...)`, `.grammar(_:)` and `.python`.
    ///
    /// - Parameter type: The format type (e.g., "json_object")
    public init(type: String) {
        self.init(type: type, jsonSchema: nil, grammar: nil)
    }

    private init(type: String, jsonSchema: JSONSchema?, grammar: String?) {
        self.type = type
        self.jsonSchema = jsonSchema
        self.grammar = grammar
    }

    /// Plain text, the default.
    public static let text = ResponseFormat(type: "text")

    /// Any valid JSON object, with no schema.
    public static let jsonObject = ResponseFormat(type: "json_object")

    /// Python code.
    public static let python = ResponseFormat(type: "python")

    /// JSON that matches a JSON Schema.
    ///
    /// - Parameter jsonSchema: The named schema to enforce.
    public static func jsonSchema(_ jsonSchema: JSONSchema) -> ResponseFormat {
        ResponseFormat(type: "json_schema", jsonSchema: jsonSchema, grammar: nil)
    }

    /// JSON that matches a JSON Schema.
    ///
    /// - Parameters:
    ///   - name: Schema name. Letters, digits, underscores and dashes, at most 64 characters.
    ///   - description: What the schema describes, shown to the model.
    ///   - schema: The JSON Schema object.
    ///   - strict: Whether the provider must follow the schema exactly. Strict mode may reject
    ///     schemas that leave properties optional or omit `additionalProperties: false`.
    public static func jsonSchema(
        name: String,
        description: String? = nil,
        schema: JSONValue,
        strict: Bool? = nil
    ) -> ResponseFormat {
        .jsonSchema(JSONSchema(name: name, description: description, schema: schema, strict: strict))
    }

    /// Text that matches a custom grammar, such as `root ::= "yes" | "no"`.
    ///
    /// - Parameter grammar: The grammar definition.
    public static func grammar(_ grammar: String) -> ResponseFormat {
        ResponseFormat(type: "grammar", jsonSchema: nil, grammar: grammar)
    }

    /// A named JSON Schema, sent as the `json_schema` object of a response format.
    public struct JSONSchema: Codable, Sendable, Equatable {
        /// Schema name. Letters, digits, underscores and dashes, at most 64 characters.
        public let name: String

        /// What the schema describes, shown to the model.
        public let description: String?

        /// The JSON Schema object. Optional only because the API allows omitting it.
        public let schema: JSONValue?

        /// Whether the provider must follow the schema exactly.
        public let strict: Bool?

        /// Creates a named JSON Schema.
        ///
        /// - Parameters:
        ///   - name: Schema name. Letters, digits, underscores and dashes, at most 64 characters.
        ///   - description: What the schema describes, shown to the model.
        ///   - schema: The JSON Schema object.
        ///   - strict: Whether the provider must follow the schema exactly.
        public init(name: String, description: String? = nil, schema: JSONValue, strict: Bool? = nil) {
            self.name = name
            self.description = description
            self.schema = schema
            self.strict = strict
        }
    }
}
