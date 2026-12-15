import Foundation
import Testing

@testable import ChatGPT

struct ChatGPTClientTests {
    @Test func sendsTheFileInsideTheRequest() throws {
        let body = try ChatGPTClient.body(
            model: "m", instructions: "leia", messages: [
                .init(.user, [.pdf(Data("pdf".utf8)), .jpeg(Data("foto".utf8)), .text("oi")]), .init(.assistant, [.text("olá")]),
            ])
        let root = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(root["store"] as? Bool == false)
        #expect(root["stream"] as? Bool == true)
        let message = try #require((root["input"] as? [[String: Any]])?.first)
        let content = try #require(message["content"] as? [[String: Any]])
        #expect(content[0]["file_data"] as? String == "data:application/pdf;base64,cGRm")
        #expect(content[1]["image_url"] as? String == "data:image/jpeg;base64,Zm90bw==")
        #expect(content[2]["text"] as? String == "oi")
        let answer = try #require((root["input"] as? [[String: Any]])?.last)
        #expect(answer["role"] as? String == "assistant")
        #expect((answer["content"] as? [[String: Any]])?.first?["type"] as? String == "output_text")
    }

    private func read(_ text: String) throws -> EventStream {
        var stream = EventStream()
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) { _ = try stream.feed(String(line)) }
        return stream
    }

    @Test func aRefusalIsAnAnswer() throws {
        let stream = try read("data: {\"type\":\"response.refusal.delta\",\"delta\":\"Não posso ajudar.\"}\n\ndata: {\"type\":\"response.completed\",\"response\":{}}\n\n")
        #expect(stream.isComplete && stream.text == "Não posso ajudar.")
    }

    @Test func joinsThePieces() throws {
        let stream = try read(
            """
            : ping
            event: response.output_text.delta
            data: {"type":"response.output_text.delta","delta":"{\\"a\\":"}

            data: {"type":"response.output_text.delta","delta":"1}"}

            data: {"type":"response.completed","response":{}}


            """)
        #expect(stream.text == "{\"a\":1}")
        #expect(stream.isComplete)
    }

    @Test(arguments: [
        (#"{"type":"response.failed","response":{"error":{"code":"subscription_sharing_usage_limit_exceeded"}}}"#, ChatGPTFailure.limitReached),
        (#"{"type":"response.incomplete","response":{"error":null,"incomplete_details":{"reason":"content_filter"}}}"#, .refused("content_filter")),
        (#"{"type":"error","code":"server_error"}"#, .unavailable),
        (#"{"type":"response.completed","response":{"output":[]}}"#, .refused("resposta vazia")),
    ])
    func explainsAFailureInTheMiddle(event: String, expected: ChatGPTFailure) {
        #expect(throws: expected) { try read("data: \(event)\n\n") }
    }

    @Test(arguments: [
        (429, "subscription_sharing_usage_limit_exceeded", ChatGPTFailure.limitReached),
        (403, "subscription_sharing_user_not_eligible", .notEligible), (400, "invalid_grant", .expired),
        (401, nil, .expired), (503, nil, .unavailable), (403, nil, .refused("403")), (400, "ruim <b>", .refused("400, ruimb")),
    ] as [(Int, String?, ChatGPTFailure)])
    func readsErrorCodes(status: Int, code: String?, expected: ChatGPTFailure) {
        #expect(ChatGPTFailure(code: code, status: status) == expected)
    }
}
