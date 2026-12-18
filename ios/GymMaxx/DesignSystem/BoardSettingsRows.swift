import SwiftUI

// Settings-style boards (design-system.md §6.6): a board of rows with an
// optional tag header and a muted line under it, a switch row and a row
// with a control on the right. Same measures as `BoardRow`: 14 pt inset,
// 48 tall at least, a hairline under each row from the inset. Switches are
// green when on (never the primary); selection is white. Used by Settings,
// Notifications, Sounds and haptics, Equipment and Coach voice.

/// A board of settings rows: an optional tag (with an optional state tag on
/// the right, like "7 days free"), the rows, then an optional muted line
/// under the board.
struct BoardGroup<Content: View>: View {
    var title: String? = nil
    /// A small steel tag on the header's right.
    var tag: String? = nil
    /// A muted line under the board.
    var foot: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Space.g2) {
            VStack(alignment: .leading, spacing: 0) {
                if let title {
                    BoardHeader {
                        Text(title).boardTag().accessibilityAddTraits(.isHeader)
                    } trailing: {
                        if let tag { StateTag(text: tag) }
                    }
                }
                content
            }
            .boardCard()
            if let foot {
                Text(foot)
                    .tSub()
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Space.g1)
            }
        }
    }
}

/// A switch on a board: an optional icon tile, the title with an optional
/// detail line, the system switch in green.
struct BoardToggleRow: View {
    let title: String
    var sub: String? = nil
    var icon: String? = nil
    @Binding var isOn: Bool
    var divider = true

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(spacing: Space.g3) {
                if let icon { BoardIconTile(symbol: icon) }
                TitleSub(title: title, sub: sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(BruutToggleStyle.on)
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
    }
}

/// A row with a control on the right (a stepper, a `SegmentedTrack`, a
/// menu): the title with an optional detail line on the left.
struct BoardControlRow<Control: View>: View {
    let title: String
    var sub: String? = nil
    var divider = true
    @ViewBuilder var control: Control

    var body: some View {
        HStack(spacing: Space.g3) {
            TitleSub(title: title, sub: sub)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Space.g2)
            control
        }
        .padding(.horizontal, 14)
        .padding(.vertical, Space.g2)
        .frame(minHeight: 48)
        .overlay(alignment: .bottom) {
            if divider { BoardRule().padding(.leading, 14) }
        }
    }
}

/// The 30 pt icon tile `BoardRow` draws, for rows built by hand: a white
/// glyph on the control grey.
struct BoardIconTile: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.bold))
            .foregroundStyle(Color.white)
            .frame(width: 30, height: 30)
            .background(Sprint.s2, in: .rect(cornerRadius: 9, style: .continuous))
            .accessibilityHidden(true)
    }
}
