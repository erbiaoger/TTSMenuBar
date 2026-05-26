import Foundation

final class TTSCredentialStore {
    private let keychain: KeychainStore
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(keychain: KeychainStore = .shared) {
        self.keychain = keychain
    }

    func read(provider: TTSProvider) throws -> TTSCredentials {
        if provider.id == "dashscope",
           let legacyAPIKey = try keychain.read(account: "DASHSCOPE_API_KEY"),
           !legacyAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return TTSCredentials(values: ["apiKey": legacyAPIKey])
        }

        guard let raw = try keychain.read(account: account(for: provider.id)) else {
            return TTSCredentials(values: [:])
        }
        guard let data = raw.data(using: .utf8) else {
            throw TTSProviderError.invalidCredentialStore
        }
        return try decoder.decode(TTSCredentials.self, from: data)
    }

    func write(_ credentials: TTSCredentials, provider: TTSProvider) throws {
        let data = try encoder.encode(credentials)
        guard let raw = String(data: data, encoding: .utf8) else {
            throw TTSProviderError.invalidCredentialStore
        }
        try keychain.write(raw, account: account(for: provider.id))

        if provider.id == "dashscope" {
            let apiKey = credentials.value(for: "apiKey")
            if apiKey.isEmpty {
                try keychain.delete(account: "DASHSCOPE_API_KEY")
            } else {
                try keychain.write(apiKey, account: "DASHSCOPE_API_KEY")
            }
        }
    }

    func delete(provider: TTSProvider) throws {
        try keychain.delete(account: account(for: provider.id))
        if provider.id == "dashscope" {
            try keychain.delete(account: "DASHSCOPE_API_KEY")
        }
    }

    private func account(for providerID: String) -> String {
        "TTS_CREDENTIALS_\(providerID.uppercased())"
    }
}
