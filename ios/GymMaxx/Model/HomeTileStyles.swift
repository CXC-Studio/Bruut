import Foundation
import Observation

/// The styles the Steps and Water tiles are drawn in (DESIGN.md, "Widgets":
/// Track, Hourly or Stride; Bottle, Loop or Glasses) and whether Track and
/// Stride show the walker. Kept in the App Group, where the widgets can
/// read the same choice. Picked in Steps' goal settings and Water
/// settings, or by touching and holding a tile.
///
/// Under -uiTesting the screenshot walk names them with launch arguments
/// (`-stepsTileStyle hourly -waterTileStyle loop -stepsTileWalker NO`) and
/// nothing is saved.
@Observable
final class HomeTileStyles {
    static let shared = HomeTileStyles()

    private(set) var steps: StepsTileStyle
    private(set) var water: WaterTileStyle
    private(set) var walker: Bool

    private let demo: Bool
    private var defaults: UserDefaults? { demo ? nil : (AppGroupStore.defaults ?? .standard) }

    init(demo: Bool = Motion.uiTesting) {
        self.demo = demo
        let source: UserDefaults? = demo ? .standard : (AppGroupStore.defaults ?? .standard)
        steps = source?.string(forKey: TileStyleKeys.steps).flatMap(StepsTileStyle.init(rawValue:)) ?? .standard
        water = source?.string(forKey: TileStyleKeys.water).flatMap(WaterTileStyle.init(rawValue:)) ?? .standard
        // A launch argument arrives as "NO", which `bool(forKey:)` reads.
        if let source, source.object(forKey: TileStyleKeys.walker) != nil {
            walker = source.bool(forKey: TileStyleKeys.walker)
        } else {
            walker = true
        }
    }

    func setSteps(_ style: StepsTileStyle) {
        guard style != steps else { return }
        steps = style
        defaults?.set(style.rawValue, forKey: TileStyleKeys.steps)
    }

    func setWater(_ style: WaterTileStyle) {
        guard style != water else { return }
        water = style
        defaults?.set(style.rawValue, forKey: TileStyleKeys.water)
    }

    func setWalker(_ on: Bool) {
        guard on != walker else { return }
        walker = on
        defaults?.set(on, forKey: TileStyleKeys.walker)
    }
}
