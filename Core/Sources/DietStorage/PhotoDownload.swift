import Foundation

public enum PhotoDownload {
    static let maxBytes = 10_000_000

    /// `nil` quando o link falha ou o arquivo é grande demais.
    public static func fetch(_ url: URL) async -> Data? {
        guard let (file, response) = try? await URLSession.shared.download(from: url) else { return nil }
        defer { try? FileManager.default.removeItem(at: file) }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
            let size = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= maxBytes
        else { return nil }
        return try? Data(contentsOf: file)
    }
}
