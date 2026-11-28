import XCTest

@testable import Something

final class MascotPlacementPreferenceTests: XCTestCase {
    private let unusedRandomPick: ([MascotPlacement]) -> MascotPlacement = { _ in
        XCTFail("A fixed preference must not pick at random")
        return .top
    }

    func test_should_default_to_left() {
        XCTAssertEqual(MascotPlacementPreference.defaultPreference, .left)
    }

    func test_should_keep_the_chosen_placement_when_it_fits() {
        let all = MascotPlacement.allCases

        XCTAssertEqual(
            MascotPlacementPreference.left.placement(among: all, pickRandom: unusedRandomPick),
            .left)
        XCTAssertEqual(
            MascotPlacementPreference.right.placement(among: all, pickRandom: unusedRandomPick),
            .right)
        XCTAssertEqual(
            MascotPlacementPreference.top.placement(among: all, pickRandom: unusedRandomPick),
            .top)
    }

    func test_should_fall_back_to_the_right_when_left_does_not_fit() {
        let placement = MascotPlacementPreference.left.placement(
            among: [.top, .right],
            pickRandom: unusedRandomPick
        )

        XCTAssertEqual(placement, .right)
    }

    func test_should_fall_back_to_the_left_when_right_does_not_fit() {
        let placement = MascotPlacementPreference.right.placement(
            among: [.top, .left],
            pickRandom: unusedRandomPick
        )

        XCTAssertEqual(placement, .left)
    }

    func test_should_fall_back_to_top_when_neither_side_fits() {
        let placement = MascotPlacementPreference.left.placement(
            among: [.top],
            pickRandom: unusedRandomPick
        )

        XCTAssertEqual(placement, .top)
    }

    func test_should_fall_back_to_the_left_when_top_does_not_fit() {
        let placement = MascotPlacementPreference.top.placement(
            among: [.left, .right],
            pickRandom: unusedRandomPick
        )

        XCTAssertEqual(placement, .left)
    }

    func test_should_keep_the_chosen_placement_when_nothing_fits() {
        let placement = MascotPlacementPreference.right.placement(
            among: [],
            pickRandom: unusedRandomPick
        )

        XCTAssertEqual(placement, .right)
    }

    func test_should_pick_at_random_among_the_fitting_placements() {
        var offered: [MascotPlacement] = []

        let placement = MascotPlacementPreference.random.placement(
            among: [.left, .top],
            pickRandom: { candidates in
                offered = candidates
                return .top
            }
        )

        XCTAssertEqual(placement, .top)
        XCTAssertEqual(offered, [.left, .top])
    }

    func test_should_pick_at_random_among_every_placement_when_nothing_fits() {
        var offered: [MascotPlacement] = []

        _ = MascotPlacementPreference.random.placement(
            among: [],
            pickRandom: { candidates in
                offered = candidates
                return .left
            }
        )

        XCTAssertEqual(offered, MascotPlacement.allCases)
    }
}
