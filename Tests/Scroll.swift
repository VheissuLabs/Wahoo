import CoreGraphics
import Foundation

@main enum ScrollTests {
  static func main() {
    var live = Strip()
    live.reconcile([11, 22, 33], focused: 22)
    live.resize(.wide)
    live.reconcile([33, 11, 22], focused: nil)
    precondition(live.focused == 22 && live.columns[live.index].width == .wide)
    live.reconcile([11, 22, 33, 44], focused: 44)
    precondition(live.columns.map(\.id) == [11, 22, 44, 33])
    live.reconcile([11, 22, 33], focused: 22)
    precondition(live.columns[live.index].width == .wide)
    var strip = Strip()
    let view = CGRect(x: -1400, y: 40, width: 1200, height: 800)
    strip.insert()
    let first = strip.layout(in: view)[0]
    strip.insert()
    var frames = strip.layout(in: view)
    precondition(frames[0] == first && frames[1].maxX == view.maxX)
    strip.insert(.wide)
    frames = strip.layout(in: view)
    precondition(frames[0].width == first.width && frames[2].maxX == view.maxX)
    strip.move(-1, swap: true)
    precondition(strip.focused == 3 && strip.columns.map(\.id) == [1, 3, 2])
    strip.insert(.third)
    precondition(strip.columns.map(\.id) == [1, 3, 4, 2])
    strip.remove()
    precondition(strip.focused == 2)
    strip.select(1)
    precondition(strip.layout(in: view).first == first)
    for width in [801, 1440, 3200] {
      let viewport = CGRect(x: -100, y: 0, width: width, height: 740)
      for id in [1, 3, 2, 3, 1] {
        strip.select(id)
        for size in Strip.Width.allCases {
          strip.resize(size)
          let frames = strip.layout(in: viewport)
          precondition(viewport.contains(frames[strip.index]))
          for (a, b) in zip(frames, frames.dropFirst()) {
            precondition(b.minX == a.maxX + strip.gap)
          }
        }
      }
    }
    while !strip.columns.isEmpty { strip.remove() }
    precondition(strip.layout(in: view).isEmpty && strip.focused == nil)
    print(
      "Scroll focus, width preservation, insertion, reordering, removal and display resizing passed"
    )
  }
}
