//
//  StructuredOutputsTests.swift
//  OpenRouterKit
//
//  Tests for response_format encoding and decoding structured replies (issue #28)
//

import Testing
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import OpenRouterKit

/// The reply type for the schema in `foodLabelSchema`.
struct FoodLabel: Codable, Equatable {
    let brand: String
    let netGrams: Int
    let kcalPerKg: Double
}

let foodLabelSchema: JSONValue = .object([
    "type": .string("object"),
    "properties": .object([
        "brand": .object(["type": .string("string")]),
        "netGrams": .object(["type": .string("integer")]),
        "kcalPerKg": .object(["type": .string("number")])
    ]),
    "required": .array([.string("brand"), .string("netGrams"), .string("kcalPerKg")]),
    "additionalProperties": .bool(false)
])

@Suite("Structured Outputs - Unit Tests")
struct StructuredOutputsUnitTests {

    private func encodedResponseFormat(_ format: ResponseFormat) throws -> [String: Any] {
        let request = ChatRequest(
            messages: [Message(role: .user, content: .string("test"))],
            model: "test-model",
            responseFormat: format
        )
        let data = try JSONEncoder().encode(request)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return try #require(json?["response_format"] as? [String: Any])
    }

    private func response(content: String?) throws -> ChatResponse {
        let message: [String: Any] = ["role": "assistant", "content": content ?? NSNull()]
        let body: [String: Any] = [
            "id": "gen-1",
            "model": "test-model",
            "choices": [["message": message, "finish_reason": "stop"]]
        ]
        let data = try JSONSerialization.data(withJSONObject: body)
        return try JSONDecoder().decode(ChatResponse.self, from: data)
    }

    // MARK: - Encoding

    @Test("The raw type initializer still encodes only the type")
    func testRawTypeInitializer() throws {
        let format = ResponseFormat(type: "json_object")
        let json = try encodedResponseFormat(format)

        #expect(format.type == "json_object")
        #expect(json["type"] as? String == "json_object")
        #expect(json.count == 1)
    }

    @Test("Formats without a payload encode only the type", arguments: [
        (ResponseFormat.text, "text"),
        (ResponseFormat.jsonObject, "json_object"),
        (ResponseFormat.python, "python")
    ])
    func testBareFormatEncoding(format: ResponseFormat, type: String) throws {
        let json = try encodedResponseFormat(format)

        #expect(json["type"] as? String == type)
        #expect(json.count == 1)
    }

    @Test("jsonSchema encodes name, description, schema and strict under json_schema")
    func testJSONSchemaEncoding() throws {
        let json = try encodedResponseFormat(.jsonSchema(
            name: "food_label",
            description: "A pet food label",
            schema: foodLabelSchema,
            strict: true
        ))

        #expect(json["type"] as? String == "json_schema")
        #expect(json.count == 2)

        let jsonSchema = try #require(json["json_schema"] as? [String: Any])
        #expect(jsonSchema["name"] as? String == "food_label")
        #expect(jsonSchema["description"] as? String == "A pet food label")
        #expect(jsonSchema["strict"] as? Bool == true)

        let schema = try #require(jsonSchema["schema"] as? [String: Any])
        #expect(schema["type"] as? String == "object")
        #expect(schema["additionalProperties"] as? Bool == false)
        #expect(schema["required"] as? [String] == ["brand", "netGrams", "kcalPerKg"])
        let properties = try #require(schema["properties"] as? [String: [String: String]])
        #expect(properties["netGrams"]?["type"] == "integer")
    }

    @Test("jsonSchema omits description and strict when nil")
    func testJSONSchemaOmitsNilFields() throws {
        let json = try encodedResponseFormat(.jsonSchema(name: "food_label", schema: foodLabelSchema))

        let jsonSchema = try #require(json["json_schema"] as? [String: Any])
        #expect(Set(jsonSchema.keys) == ["name", "schema"])
    }

    @Test("grammar encodes the grammar string")
    func testGrammarEncoding() throws {
        let json = try encodedResponseFormat(.grammar("root ::= \"yes\" | \"no\""))

        #expect(json["type"] as? String == "grammar")
        #expect(json["grammar"] as? String == "root ::= \"yes\" | \"no\"")
        #expect(json.count == 2)
    }

    // MARK: - Round Trip

    @Test("Every format survives an encode and decode round trip", arguments: [
        ResponseFormat(type: "json_object"),
        ResponseFormat.text,
        ResponseFormat.jsonObject,
        ResponseFormat.python,
        ResponseFormat.grammar("root ::= \"yes\" | \"no\""),
        ResponseFormat.jsonSchema(name: "food_label", schema: foodLabelSchema),
        ResponseFormat.jsonSchema(name: "food_label", description: "A pet food label", schema: foodLabelSchema, strict: true)
    ])
    func testRoundTrip(format: ResponseFormat) throws {
        let data = try JSONEncoder().encode(format)
        let decoded = try JSONDecoder().decode(ResponseFormat.self, from: data)

        #expect(decoded == format)
    }

    @Test("A json_schema format without a schema decodes, since the API marks schema optional")
    func testDecodingWithoutSchema() throws {
        let data = Data(#"{"type":"json_schema","json_schema":{"name":"food_label"}}"#.utf8)
        let decoded = try JSONDecoder().decode(ResponseFormat.self, from: data)

        #expect(decoded.jsonSchema?.name == "food_label")
        #expect(decoded.jsonSchema?.schema == nil)
    }

    // MARK: - Provider Preferences

    @Test("requireParameters encodes as require_parameters and is omitted when nil")
    func testRequireParametersEncoding() throws {
        let set = try JSONEncoder().encode(ProviderPreferences(requireParameters: true))
        let setJSON = try JSONSerialization.jsonObject(with: set) as? [String: Any]
        #expect(setJSON?["require_parameters"] as? Bool == true)
        #expect(try JSONDecoder().decode(ProviderPreferences.self, from: set).requireParameters == true)

        let unset = try JSONEncoder().encode(ProviderPreferences())
        let unsetJSON = try JSONSerialization.jsonObject(with: unset) as? [String: Any]
        #expect(unsetJSON?["require_parameters"] == nil)
    }

    // MARK: - Decoding the Reply

    @Test("decodeContent decodes the first choice's content")
    func testDecodeContent() throws {
        let reply = try response(content: #"{"brand":"Acme","netGrams":1500,"kcalPerKg":3650.5}"#)

        let label = try reply.decodeContent(FoodLabel.self)
        let inferred: FoodLabel = try reply.decodeContent()

        #expect(label == FoodLabel(brand: "Acme", netGrams: 1500, kcalPerKg: 3650.5))
        #expect(inferred == label)
    }

    @Test("decodeContent uses the supplied decoder")
    func testDecodeContentWithCustomDecoder() throws {
        struct SnakeLabel: Decodable { let netGrams: Int }
        let reply = try response(content: #"{"net_grams":1500}"#)
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        #expect(try reply.decodeContent(SnakeLabel.self, decoder: decoder).netGrams == 1500)
    }

    @Test("decodeContent throws valueNotFound when there is no content", arguments: [String?.none, ""])
    func testDecodeContentWithoutContent(content: String?) throws {
        let reply = try response(content: content)

        #expect {
            try reply.decodeContent(FoodLabel.self)
        } throws: { error in
            guard case DecodingError.valueNotFound = error else { return false }
            return true
        }
    }

    @Test("decodeContent throws a DecodingError when the content does not match the type")
    func testDecodeContentMismatch() throws {
        let reply = try response(content: #"{"brand":"Acme"}"#)

        #expect(throws: DecodingError.self) {
            try reply.decodeContent(FoodLabel.self)
        }
    }
}
