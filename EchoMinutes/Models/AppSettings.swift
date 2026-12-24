import Foundation
import Observation

@MainActor
@Observable
final class AppSettings {
    var providers: [ProviderConfig] = []
    var activeProviderID: UUID?
    var options: RealtimeOptions = RealtimeOptions()

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let defaultsKey = "EchoMinutes.Settings.v1"
    @ObservationIgnored private let keychainPrefix = "provider."

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        load()
    }

    var activeProvider: ProviderConfig? {
        if let id = activeProviderID, let found = providers.first(where: { $0.id == id }) {
            return found
        }
        return providers.first
    }

    func isProviderUsable(_ provider: ProviderConfig) -> Bool {
        provider.isUsable
    }

    func setActive(_ id: UUID) {
        guard providers.contains(where: { $0.id == id }) else { return }
        activeProviderID = id
        persist()
    }

    func addProvider(_ provider: ProviderConfig) {
        var copy = provider
        if copy.name.trimmed.isEmpty { copy.name = "自定义模型" }
        providers.append(copy)
        KeychainStore.set(copy.apiKey, for: keychainAccount(for: copy.id))
        if activeProviderID == nil { activeProviderID = copy.id }
        persist()
    }

    func updateProvider(_ provider: ProviderConfig) {
        guard let index = providers.firstIndex(where: { $0.id == provider.id }) else { return }
        providers[index] = provider
        KeychainStore.set(provider.apiKey, for: keychainAccount(for: provider.id))
        persist()
    }

    func deleteProvider(_ id: UUID) {
        guard let provider = providers.first(where: { $0.id == id }), !provider.isBuiltIn else { return }
        providers.removeAll { $0.id == id }
        KeychainStore.delete(keychainAccount(for: id))
        if activeProviderID == id {
            activeProviderID = providers.first?.id
        }
        persist()
    }

    /// 将内置星火服务恢复为默认地址、模型与预置 API Key。
    func resetSparkProvider() {
        guard let index = providers.firstIndex(where: { $0.isBuiltIn }) else { return }
        var fresh = DefaultProvider.makeSpark()
        fresh.id = providers[index].id
        providers[index] = fresh
        KeychainStore.set(fresh.apiKey, for: keychainAccount(for: fresh.id))
        persist()
    }

    func updateOptions(_ mutate: (inout RealtimeOptions) -> Void) {
        var copy = options
        mutate(&copy)
        copy.summaryInterval = min(120, max(8, copy.summaryInterval))
        options = copy
        persist()
    }

    // MARK: - Persistence

    private func keychainAccount(for id: UUID) -> String {
        keychainPrefix + id.uuidString
    }

    private func load() {
        guard let data = defaults.data(forKey: defaultsKey),
              let stored = try? JSONDecoder().decode(StoredSettings.self, from: data) else {
            seedDefaults()
            return
        }

        let restored = stored.providers.map { config -> ProviderConfig in
            var copy = config
            copy.apiKey = KeychainStore.get(for: keychainAccount(for: config.id))
            return copy
        }
        guard !restored.isEmpty else {
            seedDefaults()
            return
        }

        providers = restored
        if let storedID = stored.activeProviderID, restored.contains(where: { $0.id == storedID }) {
            activeProviderID = storedID
        } else {
            activeProviderID = restored.first?.id
        }
        options = stored.options
    }

    private func seedDefaults() {
        let spark = DefaultProvider.makeSpark()
        providers = [spark]
        activeProviderID = spark.id
        options = RealtimeOptions()
        KeychainStore.set(spark.apiKey, for: keychainAccount(for: spark.id))
        persist()
    }

    private func persist() {
        let stored = StoredSettings(
            providers: providers.map { $0.withoutSecret },
            activeProviderID: activeProviderID,
            options: options
        )
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: defaultsKey)
        }
    }

    private struct StoredSettings: Codable {
        var providers: [ProviderConfig]
        var activeProviderID: UUID?
        var options: RealtimeOptions
    }
}
