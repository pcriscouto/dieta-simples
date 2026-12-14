import DietDomain
import DietStorage
import Foundation
import Observation

/// As fotos que a pessoa escolheu ou que a dieta trouxe por link.
///
/// As que vêm no app são assunto da interface (`DishImage`).
@MainActor @Observable
public final class PhotoLibrary {
    public enum Failure: Error { case notAnImage, cannotSave }
    public typealias Fetch = @Sendable (URL) async -> Data?

    private var photos: [String: URL]
    @ObservationIgnored private let folder: PhotoFolder
    @ObservationIgnored private let fetch: Fetch
    @ObservationIgnored private(set) var downloading: Task<Void, Never>?

    public init(folder: URL, fetch: @escaping Fetch = PhotoDownload.fetch) {
        self.folder = PhotoFolder(folder: folder)
        self.fetch = fetch
        photos = self.folder.all()
    }

    public func url(of dish: MealOption) -> URL? { photos[dish.slug] }

    public func set(_ content: Data, crop: PhotoCrop = PhotoCrop(), for dish: MealOption) async throws(Failure) {
        try await set(content, crops: [(dish, crop)])
    }

    /// Vários pratos da mesma imagem. A tela só muda no fim, com todas as fotos de uma vez.
    public func set(_ content: Data, crops: [(dish: MealOption, crop: PhotoCrop)]) async throws(Failure) {
        var saved: [String: URL] = [:]
        defer { photos.merge(saved) { $1 } }
        do {
            for (dish, crop) in crops {
                saved[dish.slug] = try await folder.save(content, crop: crop, for: dish.slug)
            }
        } catch is PhotoFolder.NotAnImage {
            throw .notAnImage
        } catch {
            throw .cannotSave
        }
    }

    public func remove(_ dish: MealOption) {
        try? folder.remove(dish.slug)
        photos = folder.all()
    }

    /// Ao abrir o app e quando a dieta muda.
    func follow(_ change: Change) {
        if change.cause == .refreshed || change.changedDiet { download(for: change.diary.diet?.dishes ?? []) }
    }

    /// Baixa as fotos que faltam. O que falhar é tentado de novo na próxima abertura do app.
    func download(for dishes: [MealOption]) {
        downloading?.cancel()
        let missing = dishes.filter { $0.imageURL != nil && url(of: $0) == nil }
        guard !missing.isEmpty else { return }
        downloading = Task {
            for dish in missing {
                guard let link = dish.imageURL, let content = await fetch(link) else { continue }
                // Enquanto baixava, a dieta pode ter mudado ou a pessoa pode ter escolhido outra foto.
                guard !Task.isCancelled else { return }
                if url(of: dish) == nil { try? await set(content, for: dish) }
            }
        }
    }
}
