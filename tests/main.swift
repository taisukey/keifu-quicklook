import Cocoa

// Edge-case harness for the native faces. Not part of the app.
// Usage: test-harness <fixture-dir> <out-dir>
// For each *.keifu.json in fixture-dir: parse, print the counts,
// and render Chart (light + dark), Table and Cards PNGs.
let args = CommandLine.arguments
guard args.count == 3 else { print("usage: test-harness fixture-dir out-dir"); exit(2) }
let inDir = args[1], outDir = args[2]
let fm = FileManager.default
try fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)
let files = (try fm.contentsOfDirectory(atPath: inDir)).filter { $0.hasSuffix(".json") }.sorted()

func render(_ view: NSView, dark: Bool, to path: String) {
    view.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { print("  no rep for \(path)"); return }
    view.cacheDisplay(in: view.bounds, to: rep)
    if let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: path))
        print("  wrote \(path) \(png.count) bytes size=\(view.frame.size)")
    }
}

for f in files {
    let path = (inDir as NSString).appendingPathComponent(f)
    let base = (f as NSString).deletingPathExtension
    print("== \(f)")
    let data = try Data(contentsOf: URL(fileURLWithPath: path))
    guard let p = KeifuChartView.parse(data: data) else {
        print("  parse: nil (text fallback)")
        continue
    }
    print("  parse: nodes=\(p.nodes.count)/\(p.totalNodes) edges=\(p.edges.count)/\(p.totalEdges)")
    for e in p.edges {
        print("  edge \(e.from)->\(e.to) qty=\(e.qty.map { String($0) } ?? "nil") missing=\(e.missing) badge=\(KeifuChartView.edgeBadge(e) ?? "-")")
    }
    let note: String? = (p.totalNodes > p.nodes.count || p.totalEdges > p.edges.count)
        ? "Showing \(p.nodes.count) of \(p.totalNodes) nodes, \(p.edges.count) of \(p.totalEdges) edges" : nil
    render(KeifuChartView(title: f, nodes: p.nodes, edges: p.edges, note: note), dark: false, to: (outDir as NSString).appendingPathComponent(base + "-chart.png"))
    render(KeifuChartView(title: f, nodes: p.nodes, edges: p.edges, note: note), dark: true, to: (outDir as NSString).appendingPathComponent(base + "-chart-dark.png"))
    render(KeifuTableView(title: f, nodes: p.nodes, edges: p.edges, note: note), dark: false, to: (outDir as NSString).appendingPathComponent(base + "-table.png"))
    render(KeifuCardsView(title: f, nodes: p.nodes, edges: p.edges, note: note), dark: false, to: (outDir as NSString).appendingPathComponent(base + "-cards.png"))
}
print("done")
