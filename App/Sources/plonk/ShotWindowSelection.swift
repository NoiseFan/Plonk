import CoreGraphics

struct ShotWindowSelection {
    private(set) var ids: Set<CGWindowID> = []

    mutating func toggle(_ id: CGWindowID) {
        if !ids.insert(id).inserted { ids.remove(id) }
    }

    mutating func take() -> Set<CGWindowID> {
        defer { ids.removeAll() }
        return ids
    }
}
