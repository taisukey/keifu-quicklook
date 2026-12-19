import Cocoa

// Native lineage chart for keifu data, drawn with AppKit only.
//
// Why not keifu.js in a WKWebView: inside the sandboxed Quick Look
// appex the WebView never gets a WebContent process (measured
// 2026-12-19: the extension process has no child processes at all
// while the panel is open), so the panel stays permanently white.
// Drawing here runs in the extension process itself, the same way
// the plain-text path does, and reaches the Finder panel.
//
// Grammar (keifu core, keifu.js ingest): nodes {id, label, kind},
// edges {from, to, qty, label, missing}.
// - qty is coerced to a finite number at the door; a value that does
//   not coerce is dropped from the edge (core records it in issues()).
//   qty absent / null means "not stated": the core chart draws no
//   label for it, and none for qty 0 or 1 either; only qty > 1 is
//   drawn as "xN". An edge label is drawn when present.
// - an edge with a non-null `missing` marker carries the
//   missing-qty grammar ("not known yet"); it is drawn as "x?" so
//   unknown never passes as a plain edge.
// Layout: longest-path depth from the roots, one column per depth,
// children ordered near their parents. Edges are cubic curves with
// an arrowhead at the child end.
//
// Robustness caps: at most maxNodes nodes and maxEdges edges are
// drawn; anything beyond is counted and named in a note under the
// title, never silently dropped. Depth is computed by bounded
// relaxation (no recursion), so cyclic or very deep data cannot
// hang or overflow the stack; layout depth is clamped.
final class KeifuChartView: NSView {
    struct Node {
        let id: String
        let label: String
        let kind: String
    }
    struct Edge {
        let from: String
        let to: String
        let qty: Double?
        let missing: Bool
        let label: String?
    }
    struct Parsed {
        let nodes: [Node]
        let edges: [Edge]
        let totalNodes: Int
        let totalEdges: Int
    }

    static let maxNodes = 600
    static let maxEdges = 3000
    private static let maxLayoutDepth = 64

    private let title: String
    private let note: String?
    private let nodes: [Node]
    private let edges: [Edge]
    private var frames: [String: NSRect] = [:]
    private let contentSize: NSSize

    private static let boxW: CGFloat = 168
    private static let boxH: CGFloat = 46
    private static let colGap: CGFloat = 64
    private static let rowGap: CGFloat = 18
    private static let margin: CGFloat = 24
    private static let titleH: CGFloat = 36

    var nodeCount: Int { nodes.count }
    var edgeCount: Int { edges.count }

    static func formatQty(_ q: Double) -> String {
        if q == q.rounded() && abs(q) < 1e15 { return String(Int(q)) }
        return String(q)
    }

    // The one label an edge carries in the chart face, following the
    // core chart: missing first, then qty > 1, then the edge label.
    static func edgeBadge(_ e: Edge) -> String? {
        if e.missing { return "x?" }
        if let q = e.qty, q > 1 { return "x" + formatQty(q) }
        if let l = e.label, !l.isEmpty {
            // A hostile label must not become a panel-wide banner.
            let flat = l.replacingOccurrences(of: "\n", with: " ")
            return flat.count > 48 ? String(flat.prefix(48)) + "…" : flat
        }
        return nil
    }

    // Shared parse for all faces (chart / table / cards).
    // Returns nil when the data is not keifu-shaped (no nodes array,
    // or no usable node), so the caller can fall back to plain text.
    static func parse(data: Data) -> Parsed? {
        guard let root = try? JSONSerialization.jsonObject(with: data),
              let dict = root as? [String: Any],
              let rawNodeList = dict["nodes"] as? [Any] else { return nil }
        // Non-dictionary entries are skipped one by one (the core
        // filters per item too), not allowed to sink the whole file.
        let rawNodes = rawNodeList.compactMap { $0 as? [String: Any] }
        var nodes: [Node] = []
        var seen = Set<String>()
        for n in rawNodes {
            guard let id = n["id"] as? String, !id.isEmpty, !seen.contains(id) else { continue }
            seen.insert(id)
            nodes.append(Node(id: id,
                              label: (n["label"] as? String) ?? id,
                              kind: (n["kind"] as? String) ?? ""))
        }
        guard !nodes.isEmpty else { return nil }
        // Totals count what the file states (dictionary entries),
        // so the truncation note never undercounts its input.
        let totalNodes = rawNodes.count
        if nodes.count > maxNodes { nodes = Array(nodes.prefix(maxNodes)) }
        let kept = Set(nodes.map { $0.id })

        var edges: [Edge] = []
        var totalEdges = 0
        if let rawEdgeList = dict["edges"] as? [Any] {
            let rawEdges = rawEdgeList.compactMap { $0 as? [String: Any] }
            totalEdges = rawEdges.count
            for e in rawEdges {
                guard let f = e["from"] as? String, let t = e["to"] as? String,
                      kept.contains(f), kept.contains(t), f != t else { continue }
                // qty: coerce like the core (Number(...)); a value
                // that does not coerce is dropped from the edge.
                var qty: Double? = nil
                if let num = e["qty"] as? NSNumber {
                    let d = num.doubleValue
                    if d.isFinite { qty = d }
                } else if let s = e["qty"] as? String, let d = Double(s), d.isFinite {
                    qty = d
                }
                // The core grammar treats any non-null `missing`
                // value as the marker (keifu.js: c.missing != null),
                // so false / 0 / "" count as markers here too.
                let missing = e["missing"] != nil && !(e["missing"] is NSNull)
                let label = (e["label"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                if edges.count < maxEdges {
                    edges.append(Edge(from: f, to: t, qty: qty, missing: missing, label: label))
                }
            }
        }
        return Parsed(nodes: nodes, edges: edges, totalNodes: totalNodes, totalEdges: totalEdges)
    }

    static func make(data: Data, title: String) -> KeifuChartView? {
        guard let p = parse(data: data) else { return nil }
        return KeifuChartView(title: title, nodes: p.nodes, edges: p.edges, note: nil)
    }

    init(title: String, nodes: [Node], edges: [Edge], note: String? = nil) {
        self.title = title
        self.note = note
        self.nodes = nodes
        self.edges = edges

        // Depth = longest path from a root, by bounded relaxation.
        // (Recursion over parent chains could overflow the stack on
        // deep or cyclic data; this always terminates.)
        var depth: [String: Int] = [:]
        var incoming: [String: [String]] = [:]
        for n in nodes { depth[n.id] = 0 }
        for e in edges { incoming[e.to, default: []].append(e.from) }
        // An acyclic graph settles within nodes.count passes (its
        // longest path is shorter than that); the same bound keeps
        // cyclic data from inflating depths to the layout clamp.
        var passes = 0
        var changed = true
        while changed && passes < nodes.count + 1 {
            changed = false
            passes += 1
            for e in edges {
                let nd = (depth[e.from] ?? 0) + 1
                if nd > (depth[e.to] ?? 0) { depth[e.to] = nd; changed = true }
            }
        }
        for n in nodes { depth[n.id] = min(depth[n.id] ?? 0, Self.maxLayoutDepth) }

        // Order inside each column: by parent's row, then label.
        var columns: [Int: [Node]] = [:]
        for n in nodes { columns[depth[n.id] ?? 0, default: []].append(n) }
        let maxDepth = columns.keys.max() ?? 0
        var rowOf: [String: Int] = [:]
        for d in 0...maxDepth {
            var col = columns[d] ?? []
            col.sort {
                let pa = (incoming[$0.id] ?? []).map { rowOf[$0] ?? 0 }.min() ?? 0
                let pb = (incoming[$1.id] ?? []).map { rowOf[$0] ?? 0 }.min() ?? 0
                return pa != pb ? pa < pb : $0.label < $1.label
            }
            columns[d] = col
            for (i, n) in col.enumerated() { rowOf[n.id] = i }
        }
        let maxRows = columns.values.map { $0.count }.max() ?? 1

        for (d, col) in columns {
            for (i, n) in col.enumerated() {
                let x = Self.margin + CGFloat(d) * (Self.boxW + Self.colGap)
                let y = Self.margin + Self.titleH + CGFloat(i) * (Self.boxH + Self.rowGap)
                frames[n.id] = NSRect(x: x, y: y, width: Self.boxW, height: Self.boxH)
            }
        }
        let w = Self.margin * 2 + CGFloat(maxDepth + 1) * Self.boxW + CGFloat(maxDepth) * Self.colGap
        let h = Self.margin * 2 + Self.titleH + CGFloat(maxRows) * Self.boxH + CGFloat(maxRows - 1) * Self.rowGap
        self.contentSize = NSSize(width: w, height: h)
        super.init(frame: NSRect(origin: .zero, size: contentSize))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { contentSize }

    // Title and optional note, shared by the three faces.
    static func drawHeading(title: String, note: String?, margin: CGFloat) {
        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .bold),
            .foregroundColor: NSColor.labelColor,
        ]
        (title as NSString).draw(at: NSPoint(x: margin, y: margin - 6), withAttributes: titleAttrs)
        if let note = note {
            let noteAttrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 10.5),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
            (note as NSString).draw(at: NSPoint(x: margin, y: margin + 16), withAttributes: noteAttrs)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        bounds.fill()

        Self.drawHeading(title: title, note: note, margin: Self.margin)

        // Edges under the boxes.
        let edgeColor = NSColor.tertiaryLabelColor
        for e in edges {
            guard let pf = frames[e.from], let cf = frames[e.to] else { continue }
            let start = NSPoint(x: pf.maxX, y: pf.midY)
            let end = NSPoint(x: cf.minX, y: cf.midY)
            let dx = max(Self.colGap / 2, abs(end.x - start.x) / 2)
            let path = NSBezierPath()
            path.move(to: start)
            path.curve(to: end,
                       controlPoint1: NSPoint(x: start.x + dx, y: start.y),
                       controlPoint2: NSPoint(x: end.x - dx, y: end.y))
            edgeColor.setStroke()
            path.lineWidth = 1.2
            path.stroke()
            // Arrowhead at the child end, pointing +x.
            let ah = NSBezierPath()
            ah.move(to: NSPoint(x: end.x, y: end.y))
            ah.line(to: NSPoint(x: end.x - 8, y: end.y - 4))
            ah.line(to: NSPoint(x: end.x - 8, y: end.y + 4))
            ah.close()
            edgeColor.setFill()
            ah.fill()
            if let badge = Self.edgeBadge(e) {
                let s = badge as NSString
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.systemFont(ofSize: 11),
                    .foregroundColor: NSColor.secondaryLabelColor,
                ]
                let size = s.size(withAttributes: attrs)
                let mid = NSPoint(x: (start.x + end.x) / 2 - size.width / 2,
                                  y: (start.y + end.y) / 2 - size.height - 3)
                NSColor.textBackgroundColor.setFill()
                NSRect(origin: NSPoint(x: mid.x - 2, y: mid.y - 1),
                       size: NSSize(width: size.width + 4, height: size.height + 2)).fill()
                s.draw(at: mid, withAttributes: attrs)
            }
        }

        // Node boxes.
        let labelAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor.labelColor,
        ]
        let kindAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10),
            .foregroundColor: NSColor.secondaryLabelColor,
        ]
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        para.lineBreakMode = .byTruncatingTail
        var labelAttrsC = labelAttrs; labelAttrsC[.paragraphStyle] = para
        var kindAttrsC = kindAttrs; kindAttrsC[.paragraphStyle] = para
        for n in nodes {
            guard let f = frames[n.id] else { continue }
            let box = NSBezierPath(roundedRect: f, xRadius: 8, yRadius: 8)
            if n.kind == "assembly" {
                NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
                NSColor.controlAccentColor.withAlphaComponent(0.65).setStroke()
            } else {
                NSColor.controlBackgroundColor.setFill()
                NSColor.separatorColor.setStroke()
            }
            box.fill()
            box.lineWidth = 1
            box.stroke()
            let textRect = NSRect(x: f.minX + 8, y: f.minY, width: f.width - 16, height: f.height)
            if n.kind.isEmpty {
                (n.label as NSString).draw(in: NSRect(x: textRect.minX, y: f.midY - 9,
                                                      width: textRect.width, height: 18),
                                           withAttributes: labelAttrsC)
            } else {
                (n.label as NSString).draw(in: NSRect(x: textRect.minX, y: f.minY + 7,
                                                      width: textRect.width, height: 17),
                                           withAttributes: labelAttrsC)
                (n.kind as NSString).draw(in: NSRect(x: textRect.minX, y: f.minY + 25,
                                                     width: textRect.width, height: 13),
                                          withAttributes: kindAttrsC)
            }
        }
    }
}

// MARK: - Table face

// Nodes and edges as plain tables, drawn natively like the chart.
final class KeifuTableView: NSView {
    private let title: String
    private let note: String?
    private let nodes: [KeifuChartView.Node]
    private let edges: [KeifuChartView.Edge]
    private let labelOf: [String: String]
    private let contentSize: NSSize

    private static let margin: CGFloat = 24
    private static let titleH: CGFloat = 36
    private static let width: CGFloat = 720
    private static let rowH: CGFloat = 24
    private static let sectionHeadH: CGFloat = 22
    private static let colHeadH: CGFloat = 18

    init(title: String, nodes: [KeifuChartView.Node], edges: [KeifuChartView.Edge], note: String? = nil) {
        self.title = title
        self.note = note
        self.nodes = nodes
        self.edges = edges
        var m: [String: String] = [:]
        for n in nodes { m[n.id] = n.label }
        self.labelOf = m
        let h = Self.margin + Self.titleH
            + Self.sectionHeadH + Self.colHeadH + CGFloat(nodes.count) * Self.rowH
            + 16
            + Self.sectionHeadH + Self.colHeadH + CGFloat(edges.count) * Self.rowH
            + Self.margin
        self.contentSize = NSSize(width: Self.width, height: h)
        super.init(frame: NSRect(origin: .zero, size: contentSize))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { contentSize }

    private func text(_ s: String, x: CGFloat, y: CGFloat, w: CGFloat, attrs: [NSAttributedString.Key: Any]) {
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        var a = attrs; a[.paragraphStyle] = para
        (s as NSString).draw(in: NSRect(x: x, y: y, width: w, height: 16), withAttributes: a)
    }

    private func line(x0: CGFloat, x1: CGFloat, y: CGFloat, color: NSColor, width: CGFloat = 0.75) {
        color.setStroke()
        let p = NSBezierPath()
        p.move(to: NSPoint(x: x0, y: y))
        p.line(to: NSPoint(x: x1, y: y))
        p.lineWidth = width
        p.stroke()
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        bounds.fill()
        let dark = NSColor.labelColor
        let mid = NSColor.secondaryLabelColor
        let faint = NSColor.separatorColor
        let titleAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 15, weight: .bold), .foregroundColor: dark]
        let sectionAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12.5, weight: .bold), .foregroundColor: NSColor.secondaryLabelColor]
        let headAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10.5, weight: .semibold), .foregroundColor: mid]
        let cellAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12.5), .foregroundColor: dark]
        let subAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11.5), .foregroundColor: mid]
        let monoAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular), .foregroundColor: mid]

        (title as NSString).draw(at: NSPoint(x: Self.margin, y: Self.margin - 6), withAttributes: titleAttrs)
        if let note = note {
            let noteAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: mid]
            (note as NSString).draw(at: NSPoint(x: Self.margin, y: Self.margin + 16), withAttributes: noteAttrs)
        }
        let x1 = Self.width - Self.margin
        var y = Self.margin + Self.titleH

        // Nodes section. Columns: Label | Kind | ID
        ("Nodes (\(nodes.count))" as NSString).draw(at: NSPoint(x: Self.margin, y: y), withAttributes: sectionAttrs)
        y += Self.sectionHeadH
        text("LABEL", x: Self.margin, y: y, w: 230, attrs: headAttrs)
        text("KIND", x: Self.margin + 246, y: y, w: 130, attrs: headAttrs)
        text("ID", x: Self.margin + 392, y: y, w: 250, attrs: headAttrs)
        y += Self.colHeadH
        line(x0: Self.margin, x1: x1, y: y, color: mid, width: 1)
        for n in nodes {
            text(n.label, x: Self.margin, y: y + 4, w: 230, attrs: cellAttrs)
            text(n.kind, x: Self.margin + 246, y: y + 5, w: 130, attrs: subAttrs)
            text(n.id, x: Self.margin + 392, y: y + 5, w: 250, attrs: monoAttrs)
            y += Self.rowH
            line(x0: Self.margin, x1: x1, y: y, color: faint)
        }

        y += 16
        // Edges section. Columns: From | To | Qty (endpoints shown by label).
        // Qty cell: a number as stated, "?" for the missing-qty
        // grammar, blank when the edge states no qty (core behaviour).
        ("Edges (\(edges.count))" as NSString).draw(at: NSPoint(x: Self.margin, y: y), withAttributes: sectionAttrs)
        y += Self.sectionHeadH
        text("FROM", x: Self.margin, y: y, w: 230, attrs: headAttrs)
        text("TO", x: Self.margin + 246, y: y, w: 230, attrs: headAttrs)
        text("QTY", x: Self.margin + 492, y: y, w: 60, attrs: headAttrs)
        y += Self.colHeadH
        line(x0: Self.margin, x1: x1, y: y, color: mid, width: 1)
        for e in edges {
            let qtyText = e.missing ? "?" : (e.qty.map { KeifuChartView.formatQty($0) } ?? "")
            text(labelOf[e.from] ?? e.from, x: Self.margin, y: y + 4, w: 230, attrs: cellAttrs)
            text(labelOf[e.to] ?? e.to, x: Self.margin + 246, y: y + 4, w: 230, attrs: cellAttrs)
            text(qtyText, x: Self.margin + 492, y: y + 4, w: 60, attrs: cellAttrs)
            y += Self.rowH
            line(x0: Self.margin, x1: x1, y: y, color: faint)
        }
    }
}

// MARK: - Cards face

// One card per node: label, kind and id, and edge counts.
final class KeifuCardsView: NSView {
    private let title: String
    private let note: String?
    private let nodes: [KeifuChartView.Node]
    private let inCount: [String: Int]
    private let outCount: [String: Int]
    private let contentSize: NSSize

    private static let margin: CGFloat = 24
    private static let titleH: CGFloat = 36
    private static let cols: CGFloat = 3
    private static let cardW: CGFloat = 208
    private static let cardH: CGFloat = 80
    private static let gapX: CGFloat = 16
    private static let gapY: CGFloat = 14

    init(title: String, nodes: [KeifuChartView.Node], edges: [KeifuChartView.Edge], note: String? = nil) {
        self.title = title
        self.note = note
        self.nodes = nodes
        var inc: [String: Int] = [:]
        var outc: [String: Int] = [:]
        for e in edges { outc[e.from, default: 0] += 1; inc[e.to, default: 0] += 1 }
        self.inCount = inc
        self.outCount = outc
        let rows = max(1, Int(ceil(Double(nodes.count) / Double(Self.cols))))
        let w = Self.margin * 2 + Self.cols * Self.cardW + (Self.cols - 1) * Self.gapX
        let h = Self.margin + Self.titleH + CGFloat(rows) * Self.cardH + CGFloat(rows - 1) * Self.gapY + Self.margin
        self.contentSize = NSSize(width: w, height: h)
        super.init(frame: NSRect(origin: .zero, size: contentSize))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { contentSize }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        bounds.fill()
        let dark = NSColor.labelColor
        let mid = NSColor.secondaryLabelColor
        let titleAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 15, weight: .bold), .foregroundColor: dark]
        let labelAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 13, weight: .semibold), .foregroundColor: dark]
        let subAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: mid]
        let para = NSMutableParagraphStyle()
        para.lineBreakMode = .byTruncatingTail
        var labelA = labelAttrs; labelA[.paragraphStyle] = para
        var subA = subAttrs; subA[.paragraphStyle] = para

        (title as NSString).draw(at: NSPoint(x: Self.margin, y: Self.margin - 6), withAttributes: titleAttrs)
        if let note = note {
            let noteAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10.5), .foregroundColor: mid]
            (note as NSString).draw(at: NSPoint(x: Self.margin, y: Self.margin + 16), withAttributes: noteAttrs)
        }
        let startY = Self.margin + Self.titleH
        for (i, n) in nodes.enumerated() {
            let col = CGFloat(i % Int(Self.cols))
            let row = CGFloat(i / Int(Self.cols))
            let f = NSRect(x: Self.margin + col * (Self.cardW + Self.gapX),
                           y: startY + row * (Self.cardH + Self.gapY),
                           width: Self.cardW, height: Self.cardH)
            let box = NSBezierPath(roundedRect: f, xRadius: 8, yRadius: 8)
            if n.kind == "assembly" {
                NSColor.controlAccentColor.withAlphaComponent(0.12).setFill()
                NSColor.controlAccentColor.withAlphaComponent(0.65).setStroke()
            } else {
                NSColor.controlBackgroundColor.setFill()
                NSColor.separatorColor.setStroke()
            }
            box.fill()
            box.lineWidth = 1
            box.stroke()
            let inner = NSRect(x: f.minX + 10, y: f.minY, width: f.width - 20, height: f.height)
            (n.label as NSString).draw(in: NSRect(x: inner.minX, y: f.minY + 9, width: inner.width, height: 17), withAttributes: labelA)
            let second = n.kind.isEmpty ? n.id : "\(n.kind) · \(n.id)"
            (second as NSString).draw(in: NSRect(x: inner.minX, y: f.minY + 28, width: inner.width, height: 14), withAttributes: subA)
            let inc = inCount[n.id] ?? 0
            let outc = outCount[n.id] ?? 0
            let third = (inc == 0 && outc == 0) ? "no edges" : "in \(inc) · out \(outc)"
            (third as NSString).draw(in: NSRect(x: inner.minX, y: f.minY + 54, width: inner.width, height: 14), withAttributes: subA)
        }
    }
}
