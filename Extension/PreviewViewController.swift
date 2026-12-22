import Cocoa
import QuickLookUI

// Quick Look preview for keifu lineage files.
//
// Selection is by content type only, and every .json file resolves to
// public.json, so this controller is also offered plain JSON files.
// Returning an error for those does NOT make Quick Look chain to the
// system generator (measured 2026-12-19): the panel shows a generic
// card with the error's description as its title instead. So for
// non-keifu files we present the file's own text, which is what the
// system preview shows for JSON.
//
// The keifu faces are drawn natively (KeifuChartView and friends).
// keifu.js in a WKWebView was tried first and the panel stayed white
// in Finder: the sandboxed appex never gets a WebContent process
// (measured 2026-12-19: no child processes at all while the panel is
// open), so the page never renders. A data-based QLPreviewProvider
// was also tried earlier: its error return does not chain either.
//
// Faces (prototype 2026-12-19): a segmented control at the top of the
// panel switches Chart | Table | Cards. Whether clicks reach the
// control inside a real Finder panel is part of the prototype's
// question; every face drawn is recorded in the debug log.
class PreviewViewController: NSViewController, QLPreviewingController {
    private var textView: NSTextView?
    private var segmented: NSSegmentedControl?
    private var contentHost: NSView?
    private var keifuTitle = ""
    private var keifuNote: String? = nil
    private var keifuNodes: [KeifuChartView.Node] = []
    private var keifuEdges: [KeifuChartView.Edge] = []
    private let faceNames = ["chart", "table", "cards"]

    // Debug log, off by default in release builds: it records the
    // names of previewed files, so it is written only when a marker
    // file (keifu-ql-debug.enabled) exists in the extension's tmp
    // directory. Local verification creates the marker; a shipped
    // build stays silent.
    private static let debugEnabled: Bool =
        FileManager.default.fileExists(atPath: URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("keifu-ql-debug.enabled").path)

    private func debugLog(_ msg: String) {
        guard Self.debugEnabled else { return }
        let line = "\(Date()) \(msg)\n"
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("keifu-ql-debug.log")
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            if let d = line.data(using: .utf8) { h.write(d) }
            try? h.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    override func loadView() {
        self.view = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 520))
        self.preferredContentSize = NSSize(width: 720, height: 520)
    }

    // Install a child view inside the container created in loadView.
    // Never replace self.view after loadView: ViewBridge hosts the
    // exact object loadView made, and swapping it loses the Finder
    // panel's display ("View service terminated" in the host log).
    private func install(_ child: NSView) {
        for sub in self.view.subviews { sub.removeFromSuperview() }
        child.frame = self.view.bounds
        child.autoresizingMask = [.width, .height]
        self.view.addSubview(child)
    }

    func preparePreviewOfFile(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        debugLog("request: \(url.lastPathComponent)")
        if url.lastPathComponent.lowercased().hasSuffix(".keifu.json") {
            prepareKeifuPreview(at: url, completionHandler: handler)
        } else {
            prepareTextPreview(at: url, completionHandler: handler)
        }
    }

    // Read at most `limit` bytes of a file. Data(contentsOf:) on an
    // arbitrary Finder file is unbounded; a preview must never load
    // a huge file whole just to show its first screenful.
    private func readCapped(_ url: URL, limit: Int) throws -> (data: Data, truncated: Bool) {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var data = Data()
        while data.count <= limit {
            let chunk = try handle.read(upToCount: 1 << 20) ?? Data()
            if chunk.isEmpty { return (data, false) }
            data.append(chunk)
        }
        return (Data(data.prefix(limit)), true)
    }

    // MARK: - plain JSON: show the file's own text (the system view for JSON)

    private func installText(_ text: String, attributed: NSAttributedString? = nil) {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 720, height: 520))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        let tv = NSTextView(frame: scroll.bounds)
        tv.autoresizingMask = [.width]
        tv.isEditable = false
        tv.isVerticallyResizable = true
        tv.minSize = NSSize(width: 0, height: 0)
        tv.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        tv.textContainer?.widthTracksTextView = true
        tv.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        if let attributed = attributed {
            tv.textStorage?.setAttributedString(attributed)
        } else {
            tv.string = text
        }
        scroll.documentView = tv
        self.textView = tv
        install(scroll)
    }

    // MARK: - JSON syntax colouring for the text face

    // The text face is where raw data is read, so JSON there gets
    // syntax colours (colour pass 2026-12-22, the quicklooks
    // hand): keys in blue, strings in red, numbers and the
    // true / false / null literals in purple. A line that states
    // a "missing" key is washed thin vermillion, so the eye
    // matches the chart face's missing code. Colouring is capped:
    // past the cap the file shows plain, exactly as before.
    private static let highlightCap = 200_000

    private func highlightedJSON(_ text: String) -> NSAttributedString? {
        guard text.count <= Self.highlightCap else { return nil }
        let trimmed = text.drop(while: { $0 == " " || $0 == "\n" || $0 == "\r" || $0 == "\t" })
        guard trimmed.first == "{" || trimmed.first == "[" else { return nil }
        let ns = text as NSString
        let len = ns.length
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.labelColor,
        ])
        func isDigit(_ u: unichar) -> Bool { u >= 48 && u <= 57 }
        var i = 0
        while i < len {
            let u = ns.character(at: i)
            if u == 34 { // "
                var j = i + 1
                while j < len {
                    let v = ns.character(at: j)
                    if v == 92 { j += 2; continue } // backslash escape
                    if v == 34 { j += 1; break }
                    j += 1
                }
                let end = min(j, len)
                // A string followed by ':' is a key.
                var k = end
                while k < len {
                    let w = ns.character(at: k)
                    if w == 32 || w == 9 || w == 10 || w == 13 { k += 1 } else { break }
                }
                let isKey = k < len && ns.character(at: k) == 58 // :
                result.addAttribute(.foregroundColor,
                                    value: isKey ? KeifuChartView.syntaxKeyColor : KeifuChartView.syntaxStringColor,
                                    range: NSRange(location: i, length: end - i))
                i = end
            } else if u == 45 || isDigit(u) { // '-' or a digit: a number
                var j = i + 1
                while j < len {
                    let v = ns.character(at: j)
                    if isDigit(v) || v == 46 || v == 101 || v == 69 || v == 43 || v == 45 { j += 1 } else { break }
                }
                result.addAttribute(.foregroundColor, value: KeifuChartView.syntaxNumberColor,
                                    range: NSRange(location: i, length: j - i))
                i = j
            } else if u >= 97 && u <= 122 { // a literal word
                var j = i
                while j < len {
                    let v = ns.character(at: j)
                    if v >= 97 && v <= 122 { j += 1 } else { break }
                }
                let word = ns.substring(with: NSRange(location: i, length: j - i))
                if word == "true" || word == "false" || word == "null" {
                    result.addAttribute(.foregroundColor, value: KeifuChartView.syntaxNumberColor,
                                        range: NSRange(location: i, length: j - i))
                }
                i = j
            } else {
                i += 1
            }
        }
        // Wash the lines that state a "missing" key.
        var lineStart = 0
        while lineStart < len {
            let lineRange = ns.lineRange(for: NSRange(location: lineStart, length: 0))
            if ns.substring(with: lineRange).contains("\"missing\"") {
                result.addAttribute(.backgroundColor,
                                    value: KeifuChartView.missingColor.withAlphaComponent(0.08),
                                    range: lineRange)
            }
            if lineRange.upperBound <= lineStart { break }
            lineStart = lineRange.upperBound
        }
        return result
    }

    private func showText(data: Data, truncated: Bool, name: String) {
        // Decode UTF-8 first, then UTF-16 (some editors write JSON
        // that way), then lossy UTF-8 so a file never shows blank.
        var text = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(decoding: data, as: UTF8.self)
        if truncated { text += "\n…" }
        installText(text, attributed: highlightedJSON(text))
        debugLog("text view: \(name) (\(data.count) bytes)")
    }

    private func prepareTextPreview(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        do {
            let (data, truncated) = try readCapped(url, limit: 8 * 1024 * 1024)
            showText(data: data, truncated: truncated, name: url.lastPathComponent)
            handler(nil)
        } catch {
            // An error return makes the panel show the error text as
            // its title (measured); an in-panel message is clearer.
            debugLog("text view failed: \(error.localizedDescription)")
            installText("Could not read this file.\n\(error.localizedDescription)")
            handler(nil)
        }
    }

    // MARK: - keifu: three native faces with a segmented switch

    private func prepareKeifuPreview(at url: URL, completionHandler handler: @escaping (Error?) -> Void) {
        do {
            // A lineage file is small (the node cap is reached long
            // before this size). Read bounded: anything past the cap
            // goes to the text path instead of being parsed whole.
            let (data, truncated) = try readCapped(url, limit: 8 * 1024 * 1024)
            if truncated {
                // Reuse the bytes already read; do not re-read the
                // file for the fallback.
                debugLog("keifu too large, falling back to text: \(url.lastPathComponent)")
                showText(data: data, truncated: true, name: url.lastPathComponent)
                handler(nil)
                return
            }
            guard let parsed = KeifuChartView.parse(data: data) else {
                debugLog("keifu parse failed, falling back to text: \(url.lastPathComponent)")
                prepareTextPreview(at: url, completionHandler: handler)
                return
            }
            keifuTitle = url.lastPathComponent
            keifuNodes = parsed.nodes
            keifuEdges = parsed.edges
            if parsed.totalNodes > parsed.nodes.count || parsed.totalEdges > parsed.edges.count {
                keifuNote = "Showing \(parsed.nodes.count) of \(parsed.totalNodes) nodes, \(parsed.edges.count) of \(parsed.totalEdges) edges"
                debugLog("keifu truncated: \(keifuNote!)")
            } else {
                keifuNote = nil
            }

            let container = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 520))
            let seg = NSSegmentedControl(labels: ["Chart", "Table", "Cards"],
                                         trackingMode: .selectOne,
                                         target: self,
                                         action: #selector(faceChanged(_:)))
            seg.selectedSegment = 0
            seg.segmentStyle = .rounded
            seg.frame = NSRect(x: 16, y: 520 - 36, width: 228, height: 24)
            seg.autoresizingMask = [.minYMargin]
            container.addSubview(seg)
            self.segmented = seg

            let host = NSView(frame: NSRect(x: 0, y: 0, width: 720, height: 520 - 44))
            host.autoresizingMask = [.width, .height]
            container.addSubview(host)
            self.contentHost = host

            install(container)
            showFace(0)
            debugLog("keifu native: \(keifuTitle) (\(keifuNodes.count) nodes, \(keifuEdges.count) edges)")
            debugLog("face: chart (initial) \(keifuTitle)")
            handler(nil)
        } catch {
            debugLog("keifu failed, falling back to text: \(error.localizedDescription)")
            prepareTextPreview(at: url, completionHandler: handler)
        }
    }

    private func showFace(_ index: Int) {
        guard let host = contentHost else { return }
        for sub in host.subviews { sub.removeFromSuperview() }
        let face: NSView
        switch index {
        case 1:
            face = KeifuTableView(title: keifuTitle, nodes: keifuNodes, edges: keifuEdges, note: keifuNote)
        case 2:
            face = KeifuCardsView(title: keifuTitle, nodes: keifuNodes, edges: keifuEdges, note: keifuNote)
        default:
            face = KeifuChartView(title: keifuTitle, nodes: keifuNodes, edges: keifuEdges, note: keifuNote)
        }
        let scroll = NSScrollView(frame: host.bounds)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.drawsBackground = true
        scroll.backgroundColor = .textBackgroundColor
        scroll.documentView = face
        host.addSubview(scroll)
    }

    @objc private func faceChanged(_ sender: NSSegmentedControl) {
        let index = sender.selectedSegment
        guard index >= 0 && index < faceNames.count else { return }
        showFace(index)
        debugLog("face: \(faceNames[index]) (segment click) \(keifuTitle)")
    }
}
