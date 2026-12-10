import Cocoa

// MARK: - Help section
/// Settings' Help section: a bar with the search field and "Open Welcome", the bundled Resources/help.md rendered by
/// HelpMarkdown in a scrolling read-only text view, and the contents rail beside it that follows the scroll.
/// Anchor links scroll to their heading, web links open in the browser, ⌘F focuses the search field.
final class HelpSection: FlippedView, NSTextViewDelegate, NSSearchFieldDelegate {
    /// Opens the Welcome window again (AppController).
    var onOpenWelcome: (() -> Void)?

    static let barHeight: CGFloat = 44
    /// Space a heading gets above it when scrolled to the top: a recipe card's padding and a little more. Less than
    /// HelpRail.readingSlack, so the rail marks the heading scrolled to.
    private static let headingAir: CGFloat = 18

    private let textView: HelpTextView
    private let scroll = NSScrollView()
    private let search = NSSearchField()
    private let noMatch = SettingsUI.label("No match", size: 11, color: .secondaryLabelColor)
    private let rail: HelpRail
    private var anchors: [String: Int] = [:]
    private let contents: [HelpMarkdown.Heading]
    /// The headings' tops in the text view, measured once the text is laid out (the section never changes width).
    private lazy var headingTops: [CGFloat] = contents.map { top(ofCharacter: $0.location) }
    /// A rail entry scrolled to by a click keeps its mark while the text stays where the click put it: a heading near
    /// the end can't reach the top, so the rule of the scroll would mark another one.
    private var pinned: (index: Int, y: CGFloat)?
    /// The query of the last search, so a new query starts at the selection rather than after it.
    private var lastQuery = ""

    override init(frame: NSRect) {
        // TextKit 1: the Help tables are NSTextTable blocks, which TextKit 2 does not lay out.
        textView = HelpTextView(usingTextLayoutManager: false)
        // Draws the key caps and recipe cards and keeps each cap on one line.
        textView.textContainer?.replaceLayoutManager(HelpLayoutManager())
        let railX = frame.width - HelpRail.width - 12
        // The text's own width: the scroll view less the text inset and the line fragment padding on both sides.
        let textWidth = railX - 8 - 2 * (SettingsUI.contentInset - 4) - 2 * 5
        let rendered = HelpMarkdown.render(HelpSection.loadText(), textWidth: textWidth)
        contents = rendered.contents
        let bodyY = HelpSection.barHeight + 1
        rail = HelpRail(
            frame: NSRect(x: railX, y: bodyY, width: HelpRail.width, height: frame.height - bodyY),
            titles: rendered.contents.map(\.railTitle))
        super.init(frame: frame)
        let pad = SettingsUI.contentInset

        search.placeholderString = "Search Help"
        search.setAccessibilityLabel("Search Help")
        search.toolTip = "Return finds the next match, Shift-Return the one before (⌘F comes here)"
        search.delegate = self
        search.sendsWholeSearchString = true
        search.frame = NSRect(x: pad, y: (HelpSection.barHeight - 22) / 2, width: 230, height: 22)
        addSubview(search)
        noMatch.frame = NSRect(x: search.frame.maxX + 8, y: (HelpSection.barHeight - 16) / 2, width: 80, height: 16)
        noMatch.isHidden = true
        addSubview(noMatch)
        let welcome = SettingsUI.button("Open Welcome", target: self, action: #selector(openWelcome))
        welcome.sizeToFit()
        welcome.frame.origin = NSPoint(
            x: frame.width - pad - welcome.frame.width, y: (HelpSection.barHeight - welcome.frame.height) / 2)
        addSubview(welcome)
        let line = NSBox(frame: NSRect(x: 0, y: HelpSection.barHeight, width: frame.width, height: 1))
        line.boxType = .separator
        addSubview(line)

        scroll.frame = NSRect(x: 0, y: bodyY, width: railX - 8, height: frame.height - bodyY)
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        textView.frame = NSRect(origin: .zero, size: scroll.contentSize)
        textView.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: pad - 4, height: 12)
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        // Searching is the search field's: no find bar, and nothing read from or written to the shared find
        // pasteboard (a search made in another app must not show up here).
        textView.usesFindBar = false
        textView.usesFindPanel = false
        textView.onFind = { [weak self] in self?.focusSearch() }
        textView.delegate = self
        textView.linkTextAttributes = [.foregroundColor: NSColor.linkColor, .cursor: NSCursor.pointingHand]
        textView.setAccessibilityLabel("Help")
        scroll.documentView = textView
        addSubview(scroll)

        rail.onSelect = { [weak self] index in self?.showEntry(index) }
        rail.setCurrent(contents.isEmpty ? nil : 0)
        addSubview(rail)

        textView.textStorage?.setAttributedString(rendered.text)
        anchors = rendered.anchors
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self, selector: #selector(textScrolled), name: NSView.boundsDidChangeNotification,
            object: scroll.contentView)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// The bundled Help file; in a build run from the repo (no bundle), the repo's copy.
    static func loadText() -> String {
        let path = Bundle.main.path(forResource: "help", ofType: "md") ?? "Resources/help.md"
        return (try? String(contentsOfFile: path, encoding: .utf8))
            ?? "# Help\n\nThe Help file is missing from this build."
    }

    /// Puts keyboard focus in the text, so the keyboard scrolls it; ⌘F from there focuses the search field.
    func focusText() {
        window?.makeFirstResponder(textView)
    }

    /// Scrolls to the top (the section was opened again).
    func scrollToTop() {
        textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
    }

    // MARK: - Search
    /// ⌘F (Edit › Find…) anywhere in the section: focus the search field, its text selected to type over.
    private func focusSearch() {
        window?.makeFirstResponder(search)
        search.currentEditor()?.selectAll(nil)
    }

    override func performTextFinderAction(_ sender: Any?) { focusSearch() }
    @objc func performFindPanelAction(_ sender: Any?) { focusSearch() }

    /// Return finds the next match, Shift-Return the one before; both wrap around the end.
    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard control === search, selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        findInText(backwards: NSApp.currentEvent?.modifierFlags.contains(.shift) == true)
        return true
    }

    func controlTextDidChange(_ note: Notification) {
        noMatch.isHidden = true
    }

    private func findInText(backwards: Bool) {
        let query = search.stringValue
        guard !query.isEmpty else { return }
        let selection = textView.selectedRange()
        // A new query may match right where the selection is; the same query again moves on from it.
        let from = backwards || query != lastQuery ? selection.location : NSMaxRange(selection)
        lastQuery = query
        guard let found = HelpSearch.match(of: query, in: textView.string, from: from, backwards: backwards) else {
            noMatch.isHidden = false
            return
        }
        noMatch.isHidden = true
        textView.setSelectedRange(found)
        textView.scrollRangeToVisible(found)
        textView.showFindIndicator(for: found)
    }

    // MARK: - Links and the rail
    func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
        let target = (link as? String) ?? (link as? URL)?.absoluteString ?? ""
        if target.hasPrefix("#") {
            scroll(toAnchor: String(target.dropFirst()))
            return true
        }
        if let url = URL(string: target), ["http", "https", "mailto"].contains(url.scheme ?? "") {
            NSWorkspace.shared.open(url)
        }
        return true
    }

    /// Scrolls to the heading with this GitHub-style anchor ("jump-between-windows-by-direction"), as a contents link
    /// does; the rail marks it, or the section it is in. An unknown anchor does nothing.
    func scroll(toAnchor anchor: String) {
        guard let at = anchors[anchor] else { return }
        if let index = contents.firstIndex(where: { $0.location == at }) {
            showEntry(index)
        } else {
            scroll(toCharacter: at)  // the rail follows the scroll
        }
    }

    /// Scrolls to a rail entry's heading and marks it.
    private func showEntry(_ index: Int) {
        guard contents.indices.contains(index) else { return }
        scroll(toCharacter: contents[index].location)
        pinned = (index, scroll.contentView.bounds.minY)
        rail.setCurrent(index)
    }

    @objc private func textScrolled() {
        let y = scroll.contentView.bounds.minY
        if let pinned, abs(pinned.y - y) < 1 {
            rail.setCurrent(pinned.index)
            return
        }
        pinned = nil
        rail.setCurrent(HelpRail.entryBeingRead(tops: headingTops, visibleTop: y))
    }

    /// The top of the character's line in the text view (without the spacing above the line).
    private func top(ofCharacter at: Int) -> CGFloat {
        guard let layout = textView.layoutManager, at < (textView.textStorage?.length ?? 0) else { return 0 }
        let glyph = layout.glyphIndexForCharacter(at: at)
        return layout.lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil).minY + textView.textContainerOrigin.y
    }

    /// Puts the character's line at the top of the visible area, with a little air above it.
    private func scroll(toCharacter at: Int) {
        let y = max(0, top(ofCharacter: at) - HelpSection.headingAir)
        textView.scroll(NSPoint(x: 0, y: y))  // NSView.scroll keeps the point inside the document
    }

    @objc private func openWelcome() { onOpenWelcome?() }
}

// MARK: - Help text view
/// The Help text view: Edit › Find… (⌘F) goes to the section's search field instead of a find bar.
final class HelpTextView: NSTextView {
    var onFind: (() -> Void)?

    override func performTextFinderAction(_ sender: Any?) { onFind?() }
    override func performFindPanelAction(_ sender: Any?) { onFind?() }

    override func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(performTextFinderAction(_:)) || item.action == #selector(performFindPanelAction(_:))
        {
            return onFind != nil
        }
        return super.validateMenuItem(item)
    }
}

// MARK: - Help search
/// Finding text in Help: case- and accent-insensitive; a non-breaking space (inside a key cap) matches a space.
enum HelpSearch {
    /// The first match of `query` at or after `from` (backwards: the last one ending at or before `from`), wrapping
    /// around the end of the text; nil when the text has none.
    static func match(of query: String, in text: String, from: Int, backwards: Bool = false) -> NSRange? {
        let nbsp = "\u{00A0}"
        let haystack = text.replacingOccurrences(of: nbsp, with: " ") as NSString  // same UTF-16 length
        let needle = query.replacingOccurrences(of: nbsp, with: " ")
        let length = haystack.length
        let span = (needle as NSString).length
        guard span > 0, length >= span else { return nil }
        let at = min(max(0, from), length)
        var options: NSString.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        if backwards { options.insert(.backwards) }
        // The wrapped part overlaps the first by one query length less a character, for a match across `from`.
        let ranges: [NSRange] =
            backwards
            ? [
                NSRange(location: 0, length: at),
                NSRange(location: max(0, at - span + 1), length: length - max(0, at - span + 1)),
            ]
            : [
                NSRange(location: at, length: length - at),
                NSRange(location: 0, length: min(length, at + span - 1)),
            ]
        for range in ranges {
            let found = haystack.range(of: needle, options: options, range: range)
            if found.location != NSNotFound { return found }
        }
        return nil
    }
}
