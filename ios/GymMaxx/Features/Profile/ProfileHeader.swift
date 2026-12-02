import SwiftUI

// Who you are, at the top of Profile: your photo (tap to change it), your
// name, when you started, and three numbers from your log. In the board
// language: one dark card, a hairline over the numbers, gold only on the
// record count. At accessibility sizes the photo sits over the name, the
// name wraps instead of shrinking, and the numbers stack as rows.

// MARK: - Avatar

/// The profile photo, or the monogram when there isn't one. Every avatar
/// in the app should be this view, so a new photo shows everywhere at once.
struct ProfileAvatar: View {
    var size: CGFloat = 40
    @AppStorage("userName") private var name = ""
    @State private var photos = ProfilePhotoStore.shared

    var body: some View {
        ZStack {
            if let image = photos.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(.circle)
                    .transition(.opacity)
            } else {
                ProfileMonogram(name: name, size: size)
                    .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .overlay { Circle().strokeBorder(Color.white.opacity(0.10), lineWidth: max(0.5, size / 120)) }
        .animation(Motion.fade, value: photos.version)
        .task { await photos.load() }
        .accessibilityHidden(true)
    }
}

/// The avatar with no photo: your initials in the display face on a dark
/// plate, a faint ring inside like a plate's lip. With no name, a weight
/// plate. Never a grey silhouette.
struct ProfileMonogram: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        let initials = ProfilePhotoMath.initials(name)
        ZStack {
            Circle().fill(BoardPalette.steel)
            Circle()
                .strokeBorder(Color.white.opacity(0.09), lineWidth: max(1, size * 0.035))
                .padding(size * 0.085)
            if initials.isEmpty {
                BoardPlate(size: size * 0.46, color: Sprint.muted)
            } else {
                Text(initials)
                    .font(.system(size: size * (initials.count > 1 ? 0.38 : 0.46), weight: .black).width(.condensed).italic())
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    // Optical centre: the italic leans right.
                    .offset(x: -size * 0.015)
                    .padding(.horizontal, size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }
}

// MARK: - Header

/// One of the header's three numbers.
struct ProfileStat: Identifiable {
    enum Tone { case plain, gold, green }
    let id: String
    let value: String
    let label: String
    /// A short line under it: "2 of 4 this week". nil for none.
    var sub: String? = nil
    var tone: Tone = .plain
    /// The record plate beside the label.
    var plate = false
    /// What VoiceOver reads, when the words on screen aren't enough.
    var spoken: String? = nil
}

struct ProfileHeader: View {
    /// What you call yourself; empty before you've said.
    let name: String
    /// "Lifting since Oct 2026"; nil before the first workout.
    let since: String?
    /// The three numbers; empty before the first workout.
    let stats: [ProfileStat]
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var big: Bool { typeSize.isAccessibilitySize }
    private var title: String { name.isEmpty ? "You" : name }

    var body: some View {
        VStack(spacing: 0) {
            identity
                .padding(Space.g4)
            BoardRule()
            if stats.isEmpty {
                empty
            } else if big {
                stacked
            } else {
                columns
            }
        }
        .boardCard()
    }

    // MARK: Photo and name

    private var identity: some View {
        let layout = big
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.g3))
            : AnyLayout(HStackLayout(alignment: .center, spacing: Space.g4))
        return layout {
            photoButton
            VStack(alignment: .leading, spacing: Space.g1) {
                Text(title)
                    .font(.display(30, .black))
                    .textCase(.uppercase)
                    .lineLimit(big ? nil : 2)
                    .minimumScaleFactor(big ? 1 : 0.8)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let since {
                    Text(since)
                        .tSub()
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(action: onEdit) {
                    // The small secondary button, but it wraps at large sizes.
                    Text(name.isEmpty ? "Add your name and photo" : "Edit profile")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Space.g3)
                        .padding(.vertical, 6)
                        .frame(minHeight: 32)
                        .background(Sprint.s2, in: .rect(cornerRadius: Radius.small, style: .continuous))
                        .contentShape(MinHitShape())
                }
                .pressFeel()
                .padding(.top, Space.g1)
                .accessibilityIdentifier("editProfile")
            }
            if !big { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The photo is the way in: tap it to change it.
    private var photoButton: some View {
        Button(action: onEdit) {
            ProfileAvatar(size: 84)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "pencil")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Color.white)
                        .frame(width: 26, height: 26)
                        .background(Sprint.s3, in: .circle)
                        .overlay { Circle().strokeBorder(BoardPalette.surface, lineWidth: 2.5) }
                        .offset(x: 2, y: 2)
                        .dynamicTypeSize(.large)
                }
                .contentShape(.circle)
        }
        .pressFeel()
        .accessibilityLabel("Profile photo")
        .accessibilityHint("Double-tap to change.")
        .accessibilityIdentifier("profilePhoto")
    }

    // MARK: Numbers

    /// Three columns split by hairlines, the default sizes.
    private var columns: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(stats.indices, id: \.self) { i in
                if i > 0 {
                    Rectangle().fill(BoardPalette.rule).frame(width: 0.5).accessibilityHidden(true)
                }
                // Centred in its column, like every stat grid (`StatCell`).
                column(stats[i])
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.horizontal, Space.g2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 14)
    }

    private func column(_ s: ProfileStat) -> some View {
        VStack(alignment: .center, spacing: 3) {
            Text(s.value)
                .bigNumber(34, .heavy)
                .foregroundStyle(color(s.tone))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            label(s)
            if let sub = s.sub {
                Text(sub)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Sprint.muted)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .multilineTextAlignment(.center)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.spoken ?? spoken(s))
    }

    /// Accessibility sizes: one row a number, the label beside it.
    private var stacked: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(stats.indices, id: \.self) { i in
                if i > 0 { BoardRule() }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                        Text(stats[i].value)
                            .bigNumber(34, .heavy)
                            .foregroundStyle(color(stats[i].tone))
                        label(stats[i])
                    }
                    if let sub = stats[i].sub {
                        Text(sub).tSub().fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Space.g4)
                .padding(.vertical, Space.g3)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(stats[i].spoken ?? spoken(stats[i]))
            }
        }
    }

    private func label(_ s: ProfileStat) -> some View {
        HStack(spacing: 4) {
            if s.plate { BoardPlate(size: 10, color: s.tone == .gold ? Sprint.gold : Sprint.muted) }
            Text(s.label)
                .font(.system(size: 9.5, weight: .semibold))
                .tracking(0.6)
                .textCase(.uppercase)
                .foregroundStyle(Sprint.muted)
                .lineLimit(big ? nil : 1)
                .minimumScaleFactor(big ? 1 : 0.8)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        }
    }

    private func color(_ tone: ProfileStat.Tone) -> Color {
        switch tone {
        case .plain: Color.white
        case .gold: Sprint.gold
        case .green: Sprint.done
        }
    }

    private func spoken(_ s: ProfileStat) -> String {
        [ "\(s.value) \(s.label)", s.sub ].compactMap { $0 }.joined(separator: ", ")
    }

    // MARK: Nothing yet

    /// No zeros in a row: what fills this space, and when.
    private var empty: some View {
        HStack(spacing: Space.g3) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Sprint.muted)
                .frame(width: 34, height: 34)
                .background(Color.white.opacity(0.08), in: .circle)
                .accessibilityHidden(true)
            Text("Your workouts, records and streak show here after your first session.")
                .tSub()
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Space.g4)
        .padding(.vertical, Space.g3)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("profileStatsEmpty")
    }
}
