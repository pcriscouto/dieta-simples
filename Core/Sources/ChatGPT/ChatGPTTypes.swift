import Foundation

/// O que o Keychain guarda. O endereço do aparelho continua o mesmo depois de sair da conta.
public struct ChatGPTVault: Codable, Equatable, Sendable {
    var hostID = "urn:uuid:\(UUID().uuidString.lowercased())"
    var account: ChatGPTAccount?
    var hasSeenNotice = false

    public init() {}
}

public struct ChatGPTAccount: Codable, Equatable, Sendable {
    let clientID: String
    let subject: String
    public internal(set) var email: String?
    /// `nil` quando a sessão venceu: o próximo login usa a mesma conta.
    var tokens: ChatGPTTokens?
    /// `nil` deixa o app escolher.
    var model: String?
}

struct ChatGPTTokens: Codable, Equatable, Sendable {
    /// Sem esta permissão, o login funciona, mas o plano não pode ser usado.
    static let planScope = "chatgpt.tokens.use.direct"

    var access: String
    var refresh: String?
    var identity: String?
    var scopes: [String]
    var expiresAt: Date

    var canUsePlan: Bool { scopes.contains(Self.planScope) }
}

public struct ChatGPTModel: Decodable, Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    let visibility: String

    enum CodingKeys: String, CodingKey {
        case id = "slug"
        case name = "display_name"
        case visibility
    }

    init(id: String, name: String, visibility: String = "list") {
        (self.id, self.name, self.visibility) = (id, name, visibility)
    }

    public init(from decoder: any Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        id = try box.decode(String.self, forKey: .id)
        name = try box.decodeIfPresent(String.self, forKey: .name) ?? id
        visibility = try box.decode(String.self, forKey: .visibility)
    }
}

/// Um pedaço do que a pessoa manda. Vai tudo dentro do próprio pedido: este login não aceita envio de arquivos à parte.
public enum ChatGPTInput: Equatable, Sendable {
    case text(String)
    case jpeg(Data)
    case pdf(Data)

    var json: [String: Any] {
        switch self {
        case .text(let text): ["type": "input_text", "text": text]
        case .jpeg(let data):
            ["type": "input_image", "image_url": "data:image/jpeg;base64,\(data.base64EncodedString())", "detail": "high"]
        // O nome do arquivo costuma trazer o da pessoa, então não vai junto.
        case .pdf(let data):
            [
                "type": "input_file", "filename": "dieta.pdf",
                "file_data": "data:application/pdf;base64,\(data.base64EncodedString())",
            ]
        }
    }
}

/// Uma fala da conversa. O serviço não guarda nada, então as anteriores vão junto em cada pedido.
public struct ChatGPTMessage: Equatable, Sendable {
    public enum Role: String, Sendable { case user, assistant }
    public let role: Role
    public let content: [ChatGPTInput]

    public init(_ role: Role, _ content: [ChatGPTInput]) { (self.role, self.content) = (role, content) }

    var json: [String: Any] {
        let content = content.map { input -> [String: Any] in
            // O que o próprio ChatGPT disse volta com outro tipo.
            if role == .assistant, case .text(let text) = input { return ["type": "output_text", "text": text] }
            return input.json
        }
        return ["role": role.rawValue, "content": content]
    }
}

public enum ChatGPTFailure: Error, Equatable, Sendable {
    /// A pessoa fechou a página ou cancelou.
    case cancelled
    case offline
    /// O serviço está fora do ar ou ocupado.
    case unavailable
    case limitReached
    /// O plano ou a região não dá acesso.
    case notEligible
    /// Precisa entrar de novo.
    case expired
    case signIn(String)
    case keychain
    /// O serviço recusou o pedido ou respondeu o que o app não entende. O código ajuda a achar a causa.
    case refused(String)

    public var message: String {
        switch self {
        case .cancelled: "Cancelado."
        case .offline: "Verifique a internet e tente de novo."
        case .unavailable: "O ChatGPT não respondeu agora. Tente de novo em alguns minutos."
        case .limitReached: "Pode ser o do seu plano ou o deste app. Dá para ver e mudar nos ajustes do ChatGPT."
        case .notEligible: "Sua conta do ChatGPT não libera o uso do plano em outros apps."
        case .expired: "Sua sessão do ChatGPT terminou. Entre de novo para continuar."
        case .signIn(let reason): reason
        case .keychain: "Não consegui guardar o login neste iPhone. Desbloqueie o aparelho e tente de novo."
        case .refused(let code): "O ChatGPT não aceitou o pedido (\(code))."
        }
    }
}

extension ChatGPTFailure {
    /// A partir do código de erro do serviço, que pode chegar na resposta HTTP ou no meio do texto.
    init(code: String?, status: Int? = nil) {
        let code = code.map { String($0.filter { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) }.prefix(64)) }
        self =
            switch code {
            case "subscription_sharing_usage_limit_exceeded", "usage_limit_reached", "rate_limit_exceeded": .limitReached
            case "subscription_sharing_user_not_eligible", "chatpass_v2_scope_not_authorized",
                "chatpass_v2_invalid_authorization_context":
                .notEligible
            case "subscription_sharing_invalid_user", "invalid_grant", "invalid_refresh_token", "token_expired",
                "refresh_token_expired", "refresh_token_invalidated", "refresh_token_reused":
                .expired
            case "subscription_sharing_usage_unavailable", "subscription_sharing_user_unavailable", "server_error": .unavailable
            default:
                switch status {
                case 401: .expired
                case 429: .limitReached
                case let status? where status >= 500: .unavailable
                case let status?: .refused(code.map { "\(status), \($0)" } ?? "\(status)")
                case nil: .refused(code ?? "sem código")
                }
            }
    }
}

struct ChatGPTTokenReply: Decodable, Sendable {
    let access_token: String
    let refresh_token: String?
    let id_token: String?
    let token_type: String
    let expires_in: Double
    let scope: String?

    func tokens(after previous: ChatGPTTokens? = nil, now: Date) throws -> ChatGPTTokens {
        guard token_type.lowercased() == "bearer", !access_token.isEmpty, expires_in.isFinite, expires_in > 0 else {
            throw ChatGPTFailure.refused("sessão incompleta")
        }
        return ChatGPTTokens(
            access: access_token, refresh: refresh_token ?? previous?.refresh, identity: id_token ?? previous?.identity,
            scopes: scope?.split(separator: " ").map(String.init) ?? previous?.scopes ?? [],
            expiresAt: now.addingTimeInterval(expires_in))
    }
}

struct ChatGPTSigningKey: Decodable, Sendable {
    let kty: String
    let kid: String?
    let alg: String?
    let use: String?
    let n: String?
    let e: String?
}

extension Data {
    var base64URL: String {
        base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
    }

    init?(base64URL text: String) {
        let text = text.replacing("-", with: "+").replacing("_", with: "/")
        self.init(base64Encoded: text + String(repeating: "=", count: (4 - text.count % 4) % 4))
    }
}
