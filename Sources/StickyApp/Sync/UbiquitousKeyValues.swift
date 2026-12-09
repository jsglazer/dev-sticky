import Foundation
import StickySession

/// `NSUbiquitousKeyValueStore` behind the `KeyValueStoring` interface StyleSync uses. Created only
/// by the composition root (`AppModel.makeProduction`); tests use an in-memory store.
final class UbiquitousKeyValues: KeyValueStoring {
    private let store: NSUbiquitousKeyValueStore

    init(store: NSUbiquitousKeyValueStore) {
        self.store = store
        store.synchronize()
    }

    func string(forKey key: String) -> String? { store.string(forKey: key) }

    func set(_ value: String?, forKey key: String) {
        if let value { store.set(value, forKey: key) } else { store.removeObject(forKey: key) }
    }
}
