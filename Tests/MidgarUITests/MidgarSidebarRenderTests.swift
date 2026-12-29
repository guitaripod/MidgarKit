#if os(iOS) && DEBUG
import Testing
import MidgarStage
import UIKit
@testable import MidgarUI

/// The sidebar's gallery screen (`MidgarSidebarGalleryScreen`, what Xcode's previews show) drawn in a window: an item
/// of every kind, a locked row and a locked card, folded sections, upright and on its side, light and dark, at the
/// largest text size, right to left, with Increase Contrast and with Differentiate Without Colour. The waits sleep
/// rather than spin the run loop, so the stills the cells fetch on the main actor land before the picture is taken.
/// Look at the PNGs `MIDGAR_SNAPSHOT_DIR` collects: "not blank" is not a pass.
@Suite(.serialized) @MainActor struct MidgarSidebarRenderTests {
    static let upright = CGSize(width: 393, height: 852)

    @Test func rendersEveryKindUpright() async throws {
        try await check("sidebar-upright", size: Self.upright)
    }

    @Test func rendersEveryKindOnItsSide() async throws {
        try await check("sidebar-landscape", size: CGSize(width: 852, height: 393))
    }

    @Test func rendersAFoldedSectionFolded() async throws {
        try await check("sidebar-folded", look: MidgarSidebarLook(folded: ["library", "you"]))
    }

    @Test func rendersTheEndOfTheList() async throws {
        try await check("sidebar-end", atEnd: true)
    }

    /// A song's lead: a square cover, here one without a picture, which shows the note instead.
    @Test func rendersASquareLeadWithoutAPictureWithItsMark() async throws {
        var content = MidgarSidebarGallery.content
        let song = MidgarSidebarLead(
            action: "Resume", title: "Idioteque", detail: "Radiohead", progress: 0.3, art: MidgarSidebarArt("missing"),
            shape: .square, placeholderSymbol: "music.note"
        )
        content.sections[0].items[0] = MidgarSidebarItem(id: "resume", kind: .lead(song))
        try await check("sidebar-square-lead", content: content)
    }

    /// At the largest accessibility size every card and the head stack their parts, so no line is cut short beside a
    /// tile, and the head, grown with the text, rides at the top of the list and scrolls away with it. The largest
    /// standard size keeps everything side by side and the head standing still.
    @Test func stacksEveryCardAndTheHeadAtTheLargestTextSize() async throws {
        let look = MidgarSidebarLook(textSize: .accessibilityExtraExtraExtraLarge)
        try await check("sidebar-largest-text", look: look)
        try await check("sidebar-largest-text-end", look: look, atEnd: true)
        let (top, end, head, rides) = try await withOpenPanel(look: look) { _, overlay in
            let top = Self.views(MidgarSidebarCardCell.self, in: overlay).map(\.isStacked)
            let head = try #require(Self.views(MidgarSidebarHeaderButton.self, in: overlay).first)
            let type = Self.views(UILabel.self, in: head).map(\.font.pointSize).sorted()
            let avatar = Self.views(MidgarSidebarAvatar.self, in: head).first?.bounds.width
            overlay.panel.debugScrollToEnd(animated: false)
            return (top, Self.views(MidgarSidebarCardCell.self, in: overlay).map(\.isStacked), (head.isStacked, type, avatar), overlay.panel.headRides)
        }
        #expect(!top.isEmpty && top.allSatisfy { $0 }, "\(top)")
        #expect(end.count >= 2 && end.allSatisfy { $0 }, "\(end)")
        #expect(head.0)
        #expect(rides)
        let largest = UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge)
        func grown(_ style: UIFont.TextStyle, _ size: CGFloat) -> CGFloat {
            UIFontMetrics(forTextStyle: style).scaledValue(for: size, compatibleWith: largest)
        }
        let expected = [grown(.footnote, 13), grown(.headline, 17), grown(.headline, 17)]
        #expect(head.1.count == 3 && zip(head.1, expected).allSatisfy { abs($0 - $1) < 0.5 }, "the head's type is \(head.1), not \(expected)")
        #expect(abs((head.2 ?? 0) - grown(.headline, MidgarSidebarStyle.avatarDiameter)) < 0.5, "the avatar is \(head.2 ?? 0) wide")
        let (sideBySide, standardHead, standardRides) = try await withOpenPanel(look: MidgarSidebarLook(textSize: .extraExtraExtraLarge)) { _, overlay in
            (
                Self.views(MidgarSidebarCardCell.self, in: overlay).filter { !($0 is MidgarSidebarPremiumCell) }.map(\.isStacked),
                Self.views(MidgarSidebarHeaderButton.self, in: overlay).first?.isStacked,
                overlay.panel.headRides
            )
        }
        #expect(!sideBySide.isEmpty && sideBySide.allSatisfy { !$0 }, "\(sideBySide)")
        #expect(standardHead == false)
        #expect(!standardRides)
    }

    /// The tier's name stays on one line above the hero's cards at every text size, whole, however long it is.
    @Test(arguments: [UIContentSizeCategory.large, .accessibilityMedium, .accessibilityExtraLarge, .accessibilityExtraExtraExtraLarge])
    func theTiersNameStaysAboveTheHero(_ size: UIContentSizeCategory) async throws {
        var content = MidgarSidebarGallery.content
        for section in content.sections.indices {
            for item in content.sections[section].items.indices {
                guard case .premium(var premium) = content.sections[section].items[item].kind else { continue }
                premium.name = "Solar Beam Premium"
                content.sections[section].items[item].kind = .premium(premium)
            }
        }
        let name = try await withOpenPanel(look: MidgarSidebarLook(textSize: size), content: content) { _, overlay in
            try #require(Self.views(MidgarSidebarPremiumCell.self, in: overlay).first).nameBand
        }
        #expect(name.frame.height < 50, "two lines at \(size.rawValue): \(name.frame)")
        #expect(name.frame.maxY < MidgarSidebarStyle.premiumNameBand + MidgarSidebarStyle.cardGap + 24, "over the cards at \(size.rawValue): \(name.frame)")
        #expect(name.narrowest <= name.frame.width + 0.5, "cut short at \(size.rawValue): \(name)")
    }

    /// In a right-to-left language the panel floats inside the right edge and hides past it.
    @Test func comesInFromTheRightInARightToLeftLanguage() async throws {
        let look = MidgarSidebarLook(direction: .rightToLeft)
        try await check("sidebar-right-to-left", look: look)
        let (open, shut) = try await withOpenPanel(look: look) { window, overlay in
            let open = overlay.panel.convert(overlay.panel.bounds, to: window)
            overlay.place = 0
            return (open, overlay.panel.convert(overlay.panel.bounds, to: window))
        }
        #expect(abs(open.maxX - (Self.upright.width - MidgarSidebarStyle.gap)) < 0.5, "\(open)")
        #expect(shut.minX >= Self.upright.width, "\(shut)")
        let (leftOpen, leftShut) = try await withOpenPanel { window, overlay in
            let open = overlay.panel.convert(overlay.panel.bounds, to: window)
            overlay.place = 0
            return (open, overlay.panel.convert(overlay.panel.bounds, to: window))
        }
        #expect(abs(leftOpen.minX - MidgarSidebarStyle.gap) < 0.5, "\(leftOpen)")
        #expect(leftShut.maxX <= 0, "\(leftShut)")
    }

    @Test func deepensTheCardsWithIncreasedContrast() async throws {
        try await check("sidebar-contrast", look: MidgarSidebarLook(contrast: .high))
        let plain = MidgarSidebarStyle.cardBackground(pressed: false).resolvedColor(with: UITraitCollection(accessibilityContrast: .normal))
        let contrasted = MidgarSidebarStyle.cardBackground(pressed: false).resolvedColor(with: UITraitCollection(accessibilityContrast: .high))
        #expect(contrasted.cgColor.alpha > plain.cgColor.alpha)
    }

    /// With Differentiate Without Colour on, a status's dot carries a tick or an exclamation mark.
    @Test func marksHealthWithAGlyphWhenColourIsNotEnough() async throws {
        MidgarSidebarTile.marksHealthOverride = true
        defer { MidgarSidebarTile.marksHealthOverride = nil }
        try await check("sidebar-health-marked", atEnd: true)
    }

    /// What VoiceOver reads down the open panel: the header's label and then its name and line, each row by its title
    /// and badge, the one standing for where the person is as selected, a locked row with what unlocks it, a lead with
    /// its detail, a section by its name as a heading that says whether it is folded, and the shade to close it last.
    @Test func readsTheOpenPanelAsVoiceOverWould() async throws {
        let (spoken, last, heading) = try await withOpenPanel(content: Self.withoutPremium) { _, overlay in
            (
                MidgarSidebar.spokenElements(in: overlay),
                (overlay.accessibilityElements?.last as? UIView)?.accessibilityIdentifier,
                Self.views(UICollectionViewListCell.self, in: overlay).first { $0.accessibilityIdentifier == "sidebar.section.library" }
            )
        }
        #expect(spoken.contains("Profile & Settings, Marcus Ahlberg, arch · Home network"), "\(spoken)")
        #expect(spoken.contains("Resume Severance, S2 · E4 · 33 min left"), "\(spoken)")
        #expect(spoken.contains("Home, selected"), "\(spoken)")
        #expect(spoken.contains("Search"), "\(spoken)")
        #expect(spoken.contains("Downloads, 2, \(MidgarUIStrings.active)"), "\(spoken)")
        #expect(spoken.contains("Films, with Crucible Pro"), "\(spoken)")
        #expect(spoken.contains("Library"), "\(spoken)")
        #expect(spoken.firstIndex(of: "Home, selected") ?? .max < spoken.firstIndex(of: "Search") ?? 0, "\(spoken)")
        #expect(last == "sidebar.close")
        let cell = try #require(heading)
        #expect(cell.accessibilityTraits.contains(.header))
        if #available(iOS 18.0, *) {
            #expect(cell.accessibilityExpandedStatusBlock?() == .expanded)
        }
    }

    @Test func aFoldedSectionSaysItIsCollapsed() async throws {
        guard #available(iOS 18.0, *) else { return }
        let status = try await withOpenPanel(look: MidgarSidebarLook(folded: ["library"]), content: Self.withoutPremium) { _, overlay in
            Self.views(UICollectionViewListCell.self, in: overlay).first { $0.accessibilityIdentifier == "sidebar.section.library" }?.accessibilityExpandedStatusBlock?()
        }
        #expect(status == .collapsed)
    }

    /// Voice Control answers to each item's title, a lead's and an offer's action too.
    @Test func voiceControlAnswersToTitles() async throws {
        let names = try await withOpenPanel(content: Self.withoutPremium) { _, overlay in
            var names: [String: [String]] = [:]
            for scrolled in [false, true] {
                if scrolled { overlay.panel.debugScrollToEnd(animated: false) }
                for cell in Self.views(UICollectionViewCell.self, in: overlay) {
                    guard let id = cell.accessibilityIdentifier, names[id] == nil else { continue }
                    names[id] = cell.accessibilityUserInputLabels ?? []
                }
            }
            return names
        }
        #expect(names["sidebar.library.1"] == ["Films"])
        #expect(names["sidebar.resume"] == ["Severance", "Resume"])
        #expect(names["sidebar.offer"] == ["Skips that land exactly", "Set Up"])
    }

    /// VoiceOver's escape shuts the open panel, which also answers Escape on a keyboard (`MidgarSidebarHostTests`).
    @Test func escapeShutsThePanel() async throws {
        let dismissed = try await withOpenPanel { _, overlay in
            var count = 0
            overlay.onDismiss = { count += 1 }
            let escapes = overlay.keyCommands?.filter { $0.input == UIKeyCommand.inputEscape }.count
            _ = overlay.accessibilityPerformEscape()
            return (count, escapes, overlay.canBecomeFirstResponder)
        }
        #expect(dismissed.0 == 1)
        #expect(dismissed.1 == 1)
        #expect(dismissed.2)
    }

    /// A rail keeps a swipe toward open while it can still scroll back toward its start, and lets it go at its start:
    /// the left end for a swipe to the right, the right end for one to the left, where a right-to-left rail starts.
    @Test func aRailYieldsTheSwipeOnlyAtItsStart() {
        let rail = UIScrollView(frame: CGRect(x: 0, y: 0, width: 300, height: 80))
        rail.contentSize = CGSize(width: 1000, height: 80)
        #expect(rail.scrollsSideways)
        rail.contentOffset = .zero
        #expect(rail.isAtEnd(facing: 1))
        #expect(!rail.isAtEnd(facing: -1))
        rail.contentOffset = CGPoint(x: 700, y: 0)
        #expect(!rail.isAtEnd(facing: 1))
        #expect(rail.isAtEnd(facing: -1))
    }

    @Test func aLeadReadsItsDetailOrHowFarIn() {
        #expect(MidgarSidebarLead(action: "Resume", title: "Severance", detail: "33 min left", progress: 0.4).spokenValue == "33 min left")
        #expect(MidgarSidebarLead(action: "Resume", title: "Severance", progress: 0.42).spokenValue == 0.42.formatted(.percent.precision(.fractionLength(0))))
        #expect(MidgarSidebarLead(action: "Play", title: "Severance").spokenValue == nil)
    }

    /// A header whose label is its name says the name once.
    @Test func aHeaderNamedByItsLabelSaysTheNameOnce() {
        let named = MidgarSidebarHeader(name: "Flaccy", subtitle: "Trial · 5 days left")
        #expect(MidgarSidebarHeaderButton.spokenValue(of: named) == "Trial · 5 days left")
        let labelled = MidgarSidebarHeader(name: "Marcus", subtitle: "arch", spokenLabel: "Profile & Settings")
        #expect(MidgarSidebarHeaderButton.spokenValue(of: labelled) == "Marcus, arch")
        #expect(MidgarSidebarHeaderButton.spokenValue(of: MidgarSidebarHeader(name: "Flaccy", subtitle: "")) == nil)
        let marked = MidgarSidebarHeader(name: "Libra", subtitle: "live", marks: [MidgarSidebarMark(symbol: "desktopcomputer", spokenLabel: "signed out on arch")])
        #expect(MidgarSidebarHeaderButton.spokenValue(of: marked) == "live, signed out on arch")
    }

    @Test func talliesWrapOnlyBetweenEachOther() {
        let line = MidgarSidebarStatusCell.line(of: ["1,284 episodes matched", "37 recaps written"])
        #expect(line == "1,284\u{00A0}episodes\u{00A0}matched\u{00A0}· 37\u{00A0}recaps\u{00A0}written")
        #expect(line.filter { $0 == " " }.count == 1)
    }

    /// A shelf is a line of buttons, one per item it has room for, each named for VoiceOver, its lock included; the
    /// shelf itself is never a button, and a tap on a picture goes where its item goes, a locked one to the purchase.
    /// The tap is sent as UIKit sends a finger's, a touch lifting inside the picture: a plain control never sends its
    /// primary action itself, which left every picture on Solar Beam 7.0's shelf doing nothing.
    @Test func aShelfIsALineOfButtons() async throws {
        let (tiles, picked, selectable) = try await withOpenPanel(content: Self.withoutPremium) { _, overlay in
            var picked: [String] = []
            overlay.panel.onSelect = { picked.append("open " + $0.id) }
            overlay.panel.onLocked = { picked.append("locked " + $0.id) }
            let tiles = Self.views(MidgarSidebarShelfTile.self, in: overlay)
            for tile in tiles { tile.sendActions(for: .touchUpInside) }
            let shelf = try #require(Self.views(MidgarSidebarShelfCell.self, in: overlay).first)
            let list = try #require(Self.views(MidgarSidebarList.self, in: overlay).first)
            let path = try #require(list.indexPath(for: shelf))
            let selectable = overlay.panel.collectionView(list, shouldSelectItemAt: path)
            return (tiles.map { [$0.accessibilityIdentifier ?? "", $0.accessibilityLabel ?? "", $0.accessibilityValue ?? ""] }, picked, selectable)
        }
        #expect(tiles == [
            ["sidebar.recent.1", "Dune: Part Two", "1 h left, \(MidgarUIStrings.active)"],
            ["sidebar.recent.2", "Andor", "S2 · E3"],
            ["sidebar.recent.3", MidgarUIStrings.locked("Arrival", with: "Crucible Pro"), ""],
            ["sidebar.recent.4", "Shōgun", ""],
        ])
        #expect(picked == ["open recent.1", "open recent.2", "locked recent.3", "open recent.4"])
        #expect(!selectable)
    }

    /// A window shows the app's own view for its art, behind its words and across the panel in its shape, asks for it once
    /// however often its words change, and is one button that says what it is and what goes on in it; without a view its
    /// picture stands there.
    @Test func aWindowShowsTheAppsViewAndAsksForItOnce() async throws {
        func content(_ detail: String) -> MidgarSidebarContent {
            MidgarSidebarContent(sections: [MidgarSidebarSection(id: "now", items: [
                .window("now", title: "Stage", symbol: "theatermasks", art: MidgarSidebarArt("still"), detail: detail, isLive: true),
            ])])
        }
        let (asked, filled, aspect, spoken, picture) = try await withOpenPanel(content: content("One at work")) { _, overlay in
            let cell = try #require(Self.views(MidgarSidebarWindowCell.self, in: overlay).first)
            let picture = Self.views(UIImageView.self, in: cell).contains { ($0.image?.size.width ?? 0) > 200 }
            var asked = 0
            let view = UIView()
            overlay.panel.liveViews = { art in
                asked += art == MidgarSidebarArt("still") ? 1 : 0
                return view
            }
            for detail in ["Two at work", "Three at work"] {
                overlay.panel.show(content(detail), standingOn: nil)
                overlay.layoutIfNeeded()
            }
            let glass = try #require(view.superview as? MidgarSidebarWindowView)
            return (
                asked, view.frame == glass.bounds && view.isDescendant(of: cell), glass.bounds.width / glass.bounds.height,
                [cell.accessibilityLabel, cell.accessibilityValue], picture
            )
        }
        #expect(asked == 1)
        #expect(filled)
        #expect(abs(aspect - MidgarSidebarWindow.wide) < 0.02, "\(aspect)")
        #expect(spoken == ["Stage", "Three at work, \(MidgarUIStrings.active)"])
        #expect(picture, "the picture stands there until there is a view")
    }

    /// The head answers a tap, sent as a touch lifting inside it as UIKit sends a finger's, once, by opening the account.
    @Test func theHeadAnswersATap() async throws {
        let opened = try await withOpenPanel { _, overlay in
            var opened = 0
            overlay.panel.onHeader = { opened += 1 }
            let head = try #require(Self.views(MidgarSidebarHeaderButton.self, in: overlay).first)
            head.sendActions(for: .touchUpInside)
            return opened
        }
        #expect(opened == 1)
    }

    /// A tinted row draws its symbol in its tint, a tiled row a picture of its tile, and a row's picture arrives made
    /// for its place: an icon at a row's symbol size, a face as tall as a row of media's two lines.
    @Test func rowsWearTheirTintsTilesAndPictures() async throws {
        let rows = try await withOpenPanel { _, overlay in
            var found: [String: UIListContentConfiguration] = [:]
            @MainActor func collect() {
                for cell in Self.views(UICollectionViewListCell.self, in: overlay) {
                    guard let id = cell.accessibilityIdentifier, let content = cell.contentConfiguration as? UIListContentConfiguration else { continue }
                    found[id] = found[id] ?? content
                }
            }
            collect()
            let list = try #require(Self.views(MidgarSidebarList.self, in: overlay).first)
            while list.contentOffset.y + list.bounds.height < list.contentSize.height + list.adjustedContentInset.bottom {
                list.contentOffset.y += list.bounds.height / 3
                list.layoutIfNeeded()
                collect()
            }
            return found
        }
        let live = try #require(rows["sidebar.live"])
        let light = UITraitCollection(userInterfaceStyle: .light)
        #expect(live.imageProperties.tintColor?.resolvedColor(with: light) == UIColor(red: 0xE5 / 255.0, green: 0x09 / 255.0, blue: 0x14 / 255.0, alpha: 1))
        let tile = try #require(rows["sidebar.you.settings"]?.image)
        #expect(!tile.isSymbolImage)
        #expect(tile.size == CGSize(width: MidgarSidebarStyle.symbolTileSide, height: MidgarSidebarStyle.symbolTileSide))
        let icon = try #require(rows["sidebar.you.app"]?.image)
        #expect(icon.size == CGSize(width: MidgarSidebarStyle.rowArtSide, height: MidgarSidebarStyle.rowArtSide))
        let face = try #require(rows["sidebar.people.ana"])
        #expect(face.image?.size == CGSize(width: 40, height: 40))
        #expect(face.secondaryText == "Watching Severance")
        let missing = try #require(rows["sidebar.people.jon"]?.image)
        #expect(missing.size == CGSize(width: 40, height: 40), "a picture that never comes keeps its place's size")
    }

    /// What runs now moves while the panel shows and holds still once it is shut, so nothing animates out of sight.
    @Test func liveMarksMoveOnlyWhileThePanelShows() async throws {
        MidgarSidebarLiveMark.movesOverride = true
        defer { MidgarSidebarLiveMark.movesOverride = nil }
        let (open, shut) = try await withOpenPanel(content: Self.withoutPremium) { _, overlay in
            let marks = Self.views(MidgarSidebarLiveMark.self, in: overlay)
            let open = marks.map(\.isMoving)
            overlay.place = 0
            return (open, marks.map(\.isMoving))
        }
        #expect(open.count >= 2 && open.allSatisfy { $0 }, "\(open)")
        #expect(shut.allSatisfy { !$0 }, "\(shut)")
    }

    /// The premium tier is fused into the panel's top wherever its section lists it: its text is the list's first cell,
    /// the crown's ground runs from the panel's top edge to below its action, and the head stands on it in the dark
    /// appearance. The hero draws only while the panel shows and some of it is in sight below the head; scrolled away,
    /// the ground folds into the bar behind the head. VoiceOver reads it as its action and the tier, then what it holds.
    /// A test bundle has no icon, so the avatar falls back to the name's initials there; an app's own bundle names its
    /// icon in its Info.plist, which the avatar reads, alternate icons included.
    @Test func theAvatarIsTheAppsIconWhenTheBundleHasOne() {
        #expect(MidgarSidebarAvatar.appIcon(bundle: Bundle(for: MidgarSidebarAvatar.self), alternate: nil) == nil)
        #expect(MidgarSidebarAvatar.initials(of: "Solar Beam") == "SB")
    }

    @Test func premiumIsFusedIntoThePanelsTop() async throws {
        let result = try await withOpenPanel { _, overlay in
            let card = try #require(Self.views(MidgarSidebarPremiumCell.self, in: overlay).first)
            let crown = try #require(Self.views(MidgarSidebarCrown.self, in: overlay).first)
            let list = try #require(Self.views(MidgarSidebarList.self, in: overlay).first)
            let head = try #require(Self.views(MidgarSidebarHeaderButton.self, in: overlay).first)
            let first = list.visibleCells.min { $0.frame.minY < $1.frame.minY }
            let cardBottom = card.convert(card.bounds, to: crown).maxY
            let open = (crown.heroDraws, crown.groundDepth, cardBottom, first === card, head.overrideUserInterfaceStyle, crown.liftsStatusBar)
            let spoken = MidgarSidebar.spokenElements(in: overlay)
            overlay.place = 0
            let shut = crown.heroDraws || crown.liftsStatusBar
            overlay.place = 1
            overlay.panel.debugScrollToEnd(animated: false)
            let headBottom = head.convert(head.bounds, to: crown).maxY
            return (open, shut, crown.heroDraws, crown.groundDepth, headBottom, spoken)
        }
        let (open, shut, scrolled, foldedDepth, headBottom, spoken) = result
        #expect(open.0)
        #expect(abs(open.1 - open.2) < 1, "ground \(open.1), card \(open.2)")
        #expect(open.3)
        #expect(open.4 == .dark)
        #expect(open.5, "the clock turns light over the crown's ground")
        #expect(!shut)
        #expect(!scrolled)
        #expect(foldedDepth > headBottom && foldedDepth < headBottom + MidgarSidebarStyle.premiumCrownFade + 1, "\(foldedDepth) under \(headBottom)")
        #expect(spoken.contains { $0.hasPrefix("See Pro, Crucible Pro, Every film, skipped to the good part. A recap before every episode.") }, "\(spoken)")
    }

    /// A plan's line and a price's line longer than a small phone's panel go on on the next line. Cut short, one kept to
    /// itself whose music starts the free days and the other that there is a single payment.
    @Test func thePlanAndThePriceAreNeverCut() async throws {
        var content = MidgarSidebarGallery.content
        content.header = MidgarSidebarHeader(name: "Flaccy", subtitle: "Deine 7-tägige kostenlose Testphase beginnt mit deiner eigenen Musik")
        for section in content.sections.indices {
            for item in content.sections[section].items.indices {
                guard case .premium(var premium) = content.sections[section].items[item].kind else { continue }
                premium.title = "Плеер для музыки, которая принадлежит вам."
                premium.detail = "Testphase beendet · Lifetime kostet 39,99 €, einmalig"
                content.sections[section].items[item].kind = .premium(premium)
            }
        }
        let (texts, cut) = try await withOpenPanel(size: CGSize(width: 375, height: 667), content: content) { _, overlay in
            let card = try #require(Self.views(MidgarSidebarPremiumCell.self, in: overlay).first)
            let head = try #require(Self.views(MidgarSidebarHeaderButton.self, in: overlay).first)
            let labels = [card, head].flatMap { Self.views(UILabel.self, in: $0) }.filter { !$0.isHidden && $0.bounds.width > 0 }
            let cut = labels.filter { label in
                let room = CGRect(x: 0, y: 0, width: label.bounds.width, height: .greatestFiniteMagnitude)
                return label.textRect(forBounds: room, limitedToNumberOfLines: 0).height > label.bounds.height + 1
            }
            return (labels.compactMap(\.text), cut.compactMap(\.text))
        }
        for end in ["принадлежит вам.", "einmalig", "eigenen Musik"] {
            #expect(texts.contains { $0.hasSuffix(end) }, "\(texts)")
        }
        #expect(cut.isEmpty, "\(cut)")
    }

    /// An offer comes while the panel is already built: the tier grows for the price under its action, and gives the room
    /// back when the offer ends.
    @Test func theTierGrowsForAPriceThatComesLater() async throws {
        var content = MidgarSidebarGallery.content
        for section in content.sections.indices {
            for item in content.sections[section].items.indices {
                guard case .premium(var premium) = content.sections[section].items[item].kind else { continue }
                premium.detail = nil
                content.sections[section].items[item].kind = .premium(premium)
            }
        }
        var offered = content
        for section in offered.sections.indices {
            for item in offered.sections[section].items.indices {
                guard case .premium(var premium) = offered.sections[section].items[item].kind else { continue }
                premium.price = .init(now: "€4.99", regular: "€9.99")
                offered.sections[section].items[item].kind = .premium(premium)
            }
        }
        let (before, during, after, isCut) = try await withOpenPanel(content: content) { _, overlay in
            @MainActor func height(_ content: MidgarSidebarContent) throws -> CGFloat {
                overlay.panel.show(content, standingOn: nil)
                overlay.panel.layoutIfNeeded()
                return try #require(Self.views(MidgarSidebarPremiumCell.self, in: overlay).first).bounds.height
            }
            let before = try height(content)
            let during = try height(offered)
            let card = try #require(Self.views(MidgarSidebarPremiumCell.self, in: overlay).first)
            let price = try #require(Self.views(UILabel.self, in: card).first { $0.attributedText?.string.contains("€4.99") == true })
            let isCut = price.bounds.height < price.font.lineHeight || !card.bounds.contains(price.convert(price.bounds, to: card))
            return try (before, during, height(content), isCut)
        }
        #expect(during > before + 10, "\(before) then \(during)")
        #expect(after == before)
        #expect(!isCut)
    }

    /// The standing card is taken out of the list and stays inside the panel over the list, which goes on behind it down to
    /// the panel's edge and comes to rest above it; a tap on it goes where a tap on any item does. Without one the list
    /// rests at the edge again.
    @Test func theStandingCardStaysAtThePanelsFoot() async throws {
        let sizes = [Self.upright, CGSize(width: 852, height: 393)]
        for size in sizes {
            let (card, list, panel, ids, followed, rest, bare) = try await withOpenPanel(size: size) { _, overlay in
                let foot = try #require(Self.views(MidgarSidebarFoot.self, in: overlay).first)
                let list = try #require(Self.views(MidgarSidebarList.self, in: overlay).first)
                let button = try #require(Self.views(UIButton.self, in: foot).first)
                var followed: [String] = []
                overlay.panel.onSelect = { followed.append($0.id) }
                button.sendActions(for: .primaryActionTriggered)
                let frames = (foot.convert(foot.bounds, to: overlay.panel), list.convert(list.bounds, to: overlay.panel))
                let listed = list.visibleCells.compactMap(\.accessibilityIdentifier)
                let rest = list.convert(CGPoint(x: 0, y: list.bounds.maxY - list.adjustedContentInset.bottom), to: overlay.panel).y
                var content = MidgarSidebarGallery.content
                for index in content.sections.indices { content.sections[index].items.removeAll { $0.id == "write" } }
                overlay.panel.show(content, standingOn: nil)
                overlay.panel.layoutIfNeeded()
                return (frames.0, frames.1, overlay.panel.bounds, listed, followed, rest, (foot.isHidden, list.contentInset.bottom))
            }
            #expect(card.height >= 44 && panel.insetBy(dx: MidgarSidebarStyle.footMargin - 0.5, dy: MidgarSidebarStyle.footMargin - 0.5).contains(card), "\(card) in \(panel)")
            #expect(abs(list.maxY - panel.maxY) < 0.5, "\(list) goes on behind \(card)")
            #expect(abs(card.minY - rest - MidgarSidebarStyle.footGap) < 0.5, "\(card) under a list that rests at \(rest)")
            #expect(!ids.contains("sidebar.write"))
            #expect(followed == ["write"])
            #expect(bare.0 && bare.1 == 0)
        }
    }

    /// At the largest accessibility size the standing card keeps to a small part of the panel.
    @Test func theStandingCardNeverTakesThePanelFromTheList() async throws {
        let share = try await withOpenPanel(look: MidgarSidebarLook(textSize: .accessibilityExtraExtraExtraLarge)) { _, overlay in
            try #require(Self.views(MidgarSidebarFoot.self, in: overlay).first).bounds.height / overlay.panel.bounds.height
        }
        #expect(share < 0.15, "\(share) of the panel")
    }

    /// A stage whose cards carry captions tours them: the line under the headline names the card in front and follows
    /// the hand, the tier keeping its height whichever caption it shows.
    @Test func premiumToursItsCardsCaptions() async throws {
        let (first, height, card) = try await withOpenPanel { _, overlay in
            let card = try #require(Self.views(MidgarSidebarPremiumCell.self, in: overlay).first)
            let first = card.tourCaption
            card.turned(to: "poster.2")
            return (first, card.bounds.height, card)
        }
        try await Task.sleep(for: .milliseconds(700))
        #expect(first == "A recap before every episode")
        #expect(card.tourCaption == "What to Watch, picked from your own library")
        card.layoutIfNeeded()
        #expect(card.bounds.height == height)
    }

    /// Someone who owns the tier gets no premium item and no crown: the owned tier's light glows at the panel's floor,
    /// adding nothing to the list, and draws only while the panel shows.
    @Test func anOwnedTierGlowsAtTheFloor() async throws {
        var content = Self.withoutPremium
        content.floor = MidgarHeroLook(atmosphere: .aurora, palette: [MidgarHeroColor(hex: 0xE5A00D)], motes: .embers)
        let (open, crowned, shut, height) = try await withOpenPanel(content: content) { _, overlay in
            let floor = try #require(Self.views(MidgarSidebarFloor.self, in: overlay).first)
            let list = try #require(Self.views(MidgarSidebarList.self, in: overlay).first)
            let open = floor.heroDraws
            let crowned = !Self.views(MidgarSidebarCrown.self, in: overlay).isEmpty
            overlay.place = 0
            return (open, crowned, floor.heroDraws, list.contentSize.height)
        }
        let bare = try await withOpenPanel(content: Self.withoutPremium) { _, overlay in
            (Self.views(MidgarSidebarFloor.self, in: overlay).isEmpty, try #require(Self.views(MidgarSidebarList.self, in: overlay).first).contentSize.height)
        }
        #expect(open)
        #expect(!crowned)
        #expect(!shut)
        #expect(bare.0)
        #expect(bare.1 == height)
    }

    /// A spectrum floor asks the app for the music only while it draws, and a floor in any other light never asks.
    @Test func aSpectrumFloorListensOnlyWhileItShows() async throws {
        var content = Self.withoutPremium
        content.floor = MidgarHeroLook(atmosphere: .spectrum, palette: [MidgarHeroColor(hex: 0xE5A00D)], motes: .none)
        let (open, shut) = try await withOpenPanel(content: content) { _, overlay in
            let floor = try #require(Self.views(MidgarSidebarFloor.self, in: overlay).first)
            overlay.panel.floorSound = { MidgarHeroSound(bands: [0.8, 0.6], level: 0.6) }
            let open = floor.listens
            overlay.place = 0
            return (open, floor.listens)
        }
        var aurora = Self.withoutPremium
        aurora.floor = MidgarHeroLook(atmosphere: .aurora, palette: [MidgarHeroColor(hex: 0xE5A00D)], motes: .none)
        let deaf = try await withOpenPanel(content: aurora) { _, overlay in
            let floor = try #require(Self.views(MidgarSidebarFloor.self, in: overlay).first)
            overlay.panel.floorSound = { MidgarHeroSound(bands: [0.8], level: 0.6) }
            return floor.listens
        }
        #expect(open)
        #expect(!shut)
        #expect(!deaf)
    }

    /// The gallery as someone who owns its tier sees it.
    private static var withoutPremium: MidgarSidebarContent {
        var content = MidgarSidebarGallery.content
        content.sections = content.sections.filter { $0.id != "pro" }
        return content
    }

    @Test func rendersAnOwnedTierAtTheFloor() async throws {
        var content = Self.withoutPremium
        content.floor = MidgarHeroLook(atmosphere: .aurora, palette: [MidgarHeroColor(hex: 0xE5A00D), MidgarHeroColor(hex: 0xFF5A36)], motes: .embers)
        try await check("sidebar-owned-floor", content: content, atEnd: true)
    }

    @Test func premiumSpeaksItsActionAndTier() {
        let premium = MidgarSidebarPremium(
            name: "Founding Member", symbol: "flame.fill", title: "Make Embr Yours", body: "Themes and icons.", action: "Try It On",
            detail: "$9.99 once", look: MidgarHeroLook(palette: [MidgarHeroColor(hex: 0xFF6A1A)])
        )
        #expect(premium.spokenLabel == "Try It On, Founding Member")
        #expect(premium.spokenValue == "Make Embr Yours. Themes and icons.. $9.99 once")
        #expect(MidgarSidebarItem(id: "member", kind: .premium(premium)).title == "Make Embr Yours")
    }

    /// The middle of the list, where the shelf, the tiled rows and the rows of media sit, light and dark.
    @Test func rendersTheMiddleOfTheList() async throws {
        try await check("sidebar-middle", middle: true)
    }

    private func check(
        _ name: String, size: CGSize = Self.upright, look: MidgarSidebarLook = MidgarSidebarLook(),
        content: MidgarSidebarContent = MidgarSidebarGallery.content, atEnd: Bool = false, middle: Bool = false
    ) async throws {
        var light = look
        light.style = .light
        var dark = look
        dark.style = .dark
        let lightPicture = try await snapshot("\(name)-light", size: size, look: light, content: content, atEnd: atEnd, middle: middle)
        let darkPicture = try await snapshot("\(name)-dark", size: size, look: dark, content: content, atEnd: atEnd, middle: middle)
        #expect(lightPicture != darkPicture, "\(name) looks the same in light and dark")
    }

    private func snapshot(_ name: String, size: CGSize, look: MidgarSidebarLook, content: MidgarSidebarContent, atEnd: Bool, middle: Bool = false) async throws -> Data {
        try await withOpenPanel(size: size, look: look, content: content, atEnd: atEnd, middle: middle) { window, _ in
            let image = UIGraphicsImageRenderer(size: size).image { context in
                window.layer.render(in: context.cgContext)
            }
            let data = try #require(image.pngData())
            if let path = ProcessInfo.processInfo.environment["MIDGAR_SNAPSHOT_DIR"], !path.isEmpty {
                let directory = URL(fileURLWithPath: path, isDirectory: true)
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try data.write(to: directory.appendingPathComponent("ios-\(name).png"))
            }
            return data
        }
    }

    /// The gallery screen in a window of `size` in the fixtures' theme, without glass (a layer render draws nothing once
    /// glass is in the tree), handed to `body` once its stills have landed.
    private func withOpenPanel<T>(
        size: CGSize = Self.upright, look: MidgarSidebarLook = MidgarSidebarLook(), content: MidgarSidebarContent = MidgarSidebarGallery.content,
        atEnd: Bool = false, middle: Bool = false, _ body: (UIWindow, MidgarSidebarOverlayView) throws -> T
    ) async throws -> T {
        let previousTheme = MidgarTheme.current
        MidgarTheme.install(RenderFixtures.theme, center: NotificationCenter())
        MidgarSidebarPanel.prefersGlass = false
        defer {
            MidgarTheme.install(previousTheme, center: NotificationCenter())
            MidgarSidebarPanel.prefersGlass = true
        }
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        let screen = MidgarSidebarGalleryScreen(look, content: content)
        window.rootViewController = screen
        window.isHidden = false
        defer { window.isHidden = true }
        screen.view.frame = window.bounds
        try await Task.sleep(for: .milliseconds(600))
        screen.view.setNeedsLayout()
        screen.view.layoutIfNeeded()
        if atEnd || middle {
            screen.overlay.panel.debugScrollToEnd(animated: false)
            if middle, let list = Self.views(MidgarSidebarList.self, in: screen.overlay).first {
                list.contentOffset.y /= 2
                list.layoutIfNeeded()
            }
            try await Task.sleep(for: .milliseconds(600))
        }
        try await Task.sleep(for: .milliseconds(300))
        return try body(window, screen.overlay)
    }

    /// Every view of `type` under `root` that is on screen.
    private static func views<V: UIView>(_ type: V.Type, in root: UIView) -> [V] {
        var found: [V] = []
        func walk(_ view: UIView) {
            guard !view.isHidden else { return }
            if let match = view as? V, view.convert(view.bounds, to: root).intersects(root.bounds) { found.append(match) }
            view.subviews.forEach(walk)
        }
        walk(root)
        return found
    }
}
#endif
