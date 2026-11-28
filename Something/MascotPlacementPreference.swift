/// The placement of the mascot that the user picks in the settings window.
enum MascotPlacementPreference: String, CaseIterable, Identifiable {
    case left
    case right
    case top
    /// A placement picked at random on each open, among those that fit the screen.
    case random

    /// A fixed side, because a mascot that moves on every open distracts (issue #82).
    static let defaultPreference = MascotPlacementPreference.left

    var id: String { rawValue }

    var title: String {
        switch self {
        case .left: return "Left"
        case .right: return "Right"
        case .top: return "Top"
        case .random: return "Random"
        }
    }

    /// The placements to try in order: the chosen one first, then the opposite
    /// side, so that a side preference stays beside the launcher when it can.
    /// Nil for `random`.
    var fallbackOrder: [MascotPlacement]? {
        switch self {
        case .left: return [.left, .right, .top]
        case .right: return [.right, .left, .top]
        case .top: return [.top, .left, .right]
        case .random: return nil
        }
    }

    /// The placement to show among `fitting`, the placements that fit the screen.
    /// `pickRandom` picks for `random`. A chosen placement that does not fit falls
    /// back along `fallbackOrder`; with no fitting placement at all, the chosen
    /// one is kept, because the mascot must still appear.
    func placement(
        among fitting: [MascotPlacement],
        pickRandom: ([MascotPlacement]) -> MascotPlacement
    ) -> MascotPlacement {
        guard let order = fallbackOrder else {
            return pickRandom(fitting.isEmpty ? MascotPlacement.allCases : fitting)
        }
        return order.first(where: { fitting.contains($0) }) ?? order[0]
    }
}
