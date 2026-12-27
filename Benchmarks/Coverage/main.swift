import Foundation

// Time only the geometry used by DesktopController, without querying WindowServer.
let desktop = CGRect(x: 0, y: 0, width: 1440, height: 900)
let scattered = (0..<120).map { i in
    CGRect(x: i * 137 % 1200, y: i * 83 % 740, width: 240, height: 160)
}
let halves = desktop.divided(atDistance: 720, from: .minXEdge)
let cases: [(String, [CGRect], Int)] = [
    ("maximized first", [desktop] + scattered, 10000),
    ("tiled first", [halves.slice, halves.remainder] + scattered, 10000),
    ("eight floating", Array(scattered.prefix(8)), 1000),
    ("maximized behind eight", Array(scattered.prefix(8)) + [desktop], 1000),
    ("120 floating", scattered, 10),
    ("other display", scattered.map { $0.offsetBy(dx: 1440, dy: 0) }, 1000),
]
for (name, windows, iterations) in cases {
    var samples = [Double]()
    var covered = 0
    for _ in 0..<7 {
        let start = DispatchTime.now().uptimeNanoseconds
        for _ in 0..<iterations {
            if WindowCoverage.isCovered(desktop, by: windows) { covered += 1 }
        }
        let elapsed = DispatchTime.now().uptimeNanoseconds - start
        samples.append(Double(elapsed) / Double(iterations))
    }
    print(name, samples.sorted()[3], "ns/call, covered:", covered)
}
