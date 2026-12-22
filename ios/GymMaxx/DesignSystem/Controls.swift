import SwiftUI

// The board language's controls and headers (design-system.md §3, §6.4,
// §6.5): the chip, the state tag, the quiet button, the segmented track
// for a value inside a board, the page tabs for whole panes, the tab
// roots' slim header, the info sheet's header, the form sheet's top row
// and the sheet chrome.
// Selection is white, never the primary: picking is a state, not the action.

// MARK: - Chip

/// A board's chip: grey at rest, white with black text when picked. 34 pt
/// (30 small) drawn, 44 pt to tap.
struct Chip: View {
    let title: String
    var selected = false
    var small = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(small ? .footnote.weight(.bold) : .subheadline.weight(.bold))
                .lineLimit(1)
                .padding(.horizontal, small ? 10 : Space.g3)
                .frame(minHeight: small ? 30 : 34)
                .foregroundStyle(selected ? Color.black : Color.white)
                .background(selected ? Color.white : Sprint.s2, in: .capsule)
                .hitArea44()
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - State tag

/// A small tag that isn't tappable: steel for a lighter week, amber for a
/// kit warning, white 14% for "Yours". Caps, 20 tall. On a card's title
/// line it is Home's chip: a white 10% capsule unless a tint is given.
struct StateTag: View {
    let text: String
    /// Nil: steel, or white 10% on a title line.
    var tint: Color? = nil
    var ink: Color = .white

    @Environment(\.boardTitle) private var onTitle

    var body: some View {
        if onTitle {
            Text(text)
                .font(.caption2.weight(.bold))
                .tracking(0.8)
                .textCase(.uppercase)
                .foregroundStyle(ink)
                .padding(.horizontal, 8)
                .frame(height: 20)
                .background(tint ?? BoardPalette.titleTag, in: .capsule)
                .lineLimit(1)
        } else {
            Text(text)
                .font(.caption2.weight(.bold))
                .tracking(0.5)
                .textCase(.uppercase)
                .foregroundStyle(ink)
                .padding(.horizontal, 7)
                .frame(height: 20)
                .background(tint ?? BoardPalette.steel, in: .rect(cornerRadius: Radius.micro, style: .continuous))
                .lineLimit(1)
        }
    }
}

// MARK: - Quiet button

/// A quiet action on a board: white on 8%, 36 drawn, 44 to tap. Never
/// primary: the band below is the screen's one action. The label for a
/// `Button` or `NavigationLink` with `.buttonStyle(.plain)`.
struct QuietButton: View {
    let title: String
    let icon: String

    var body: some View {
        Label(title, systemImage: icon)
            .font(.footnote.weight(.semibold))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(.white)
            .lineLimit(1)
            .padding(.horizontal, Space.g3)
            .frame(minHeight: 36)
            .background(Color.white.opacity(0.08), in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
    }
}

// MARK: - Segmented track

/// A value switch inside a board: equal segments on one dark track, the
/// picked one a white pill. 36 drawn, 44 to tap, a selection tick on each
/// change. `select` runs only for a segment that isn't already picked; the
/// caller animates its own change.
struct SegmentedTrack<Option: Hashable>: View {
    let options: [Option]
    let selected: Option
    let title: (Option) -> String
    /// Each segment's accessibility identifier.
    var identifier: (Option) -> String = { _ in "" }
    /// What VoiceOver calls the whole switch.
    var label: String = ""
    let select: (Option) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let on = option == selected
                Button {
                    guard option != selected else { return }
                    Feel.selection()
                    select(option)
                } label: {
                    Text(title(option))
                        .font(.subheadline.weight(on ? .bold : .semibold))
                        .foregroundStyle(on ? Color.black : Sprint.muted)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(on ? Color.white : Color.clear, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .frame(minHeight: Space.minHit)
                .contentShape(.rect)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier(identifier(option))
            }
        }
        .padding(.horizontal, 4)
        .background(Color.white.opacity(0.08), in: .capsule)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

// MARK: - Page tabs

/// Whole panes, one at a time: heavy caps across the width, the picked one
/// white with a bar under it, a hairline under the row, 44 tall. Pin it
/// under the header it belongs to. `select` runs only for a pane that isn't
/// already picked.
struct PageTabs<Option: Hashable>: View {
    let options: [Option]
    let selected: Option
    let title: (Option) -> String
    /// Each tab's accessibility identifier.
    var identifier: (Option) -> String = { _ in "" }
    let select: (Option) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { option in
                let on = option == selected
                Button {
                    guard option != selected else { return }
                    select(option)
                } label: {
                    VStack(spacing: 0) {
                        Text(title(option))
                            .boardTag(17)
                            .foregroundStyle(on ? Color.white : Sprint.muted)
                            .frame(maxWidth: .infinity, minHeight: 44)
                        Rectangle()
                            .fill(on ? Color.white : Color.clear)
                            .frame(height: 2)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                .accessibilityIdentifier(identifier(option))
            }
        }
        .padding(.horizontal, Space.gutter)
        .background(Sprint.bg)
        .overlay(alignment: .bottom) { BoardRule() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Section")
    }
}

// MARK: - Headers

/// A tab root's header: one slim row instead of a big title. A small line,
/// the title in the display face (stamped in once), and the avatar that
/// opens Profile. 44 pt, so the first board starts right under it.
struct RootHeader: View {
    let small: String
    let title: String
    var stamps = true

    var body: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            VStack(alignment: .leading, spacing: 0) {
                Text(small).tCap()
                Text(title)
                    .font(.display(28, .black))
                    .textCase(.uppercase)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .stampIn(enabled: stamps)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.g2)
            ProfileButton()
        }
        .frame(minHeight: 44)
    }
}

/// Your profile photo, or the monogram (ProfileAvatar), on every tab's
/// header. It opens the one Profile over the tabs (`ProfilePresenter`),
/// never a copy pushed onto the tab. The photo ends on the page's right
/// edge; its 44 pt tap area runs to the left of it.
struct ProfileButton: View {
    var size: CGFloat = 40

    var body: some View {
        Button { ProfilePresenter.shared.show() } label: { Avatar(size: size).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(.rect) }
            .buttonStyle(BruutPressStyle())
            .accessibilityLabel("Your profile")
            .accessibilityIdentifier("profileButton")
    }
}

/// An info sheet's header: the title in the display face on the left, the
/// × on the right. Goes at the top of the sheet's content, inside the
/// screen margin.
struct SheetHeader: View {
    let title: String
    let close: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Space.g3) {
            Text(title)
                .font(.display(22, .heavy))
                .textCase(.uppercase)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Space.g2)
            CloseButton(action: close)
        }
        .frame(minHeight: 44)
    }
}

/// A form sheet's top row when it has no navigation bar: Cancel on the
/// leading edge, the title centred in the system's 17 pt semibold, and no
/// trailing Done, because the save is the primary button at the sheet's
/// foot. Goes at the top of the sheet's content, inside the screen margin.
struct FormSheetBar: View {
    let title: String
    /// The Cancel button's accessibility identifier.
    var identifier = "sheetCancel"
    let cancel: () -> Void

    var body: some View {
        ZStack {
            Text(title)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 76)
                .accessibilityAddTraits(.isHeader)
            HStack {
                Button("Cancel", action: cancel)
                    .font(.body)
                    .foregroundStyle(Color.white)
                    .frame(minHeight: Space.minHit)
                    .contentShape(.rect)
                    .accessibilityIdentifier(identifier)
                Spacer(minLength: 0)
            }
        }
        .frame(minHeight: 44)
    }
}

extension View {
    /// The one sheet chrome: the grabber, the page's plain black behind
    /// the cards (no grain), and the detents asked for.
    func bruutSheet(_ detents: Set<PresentationDetent> = [.large]) -> some View {
        presentationDetents(detents)
            .presentationDragIndicator(.visible)
            .presentationBackground(Sprint.bg)
            // A sheet covers the nav: its pages keep no room for it.
            .environment(\.navRoom, 0)
    }
}
