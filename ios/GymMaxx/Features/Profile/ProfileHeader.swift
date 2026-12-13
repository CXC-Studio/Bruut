import SwiftUI

// Who you are, at the top of Profile: your photo (tap to change it), your
// name, when you started, and three numbers from your log.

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
                // Unbounded, like every name in the AHEAD style.
                Text(initials)
                    .font(.custom(AheadFont.bold, fixedSize: size * (initials.count > 1 ? 0.32 : 0.4)))
                    .tracking(-size * 0.016)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }
}

// MARK: - Header

/// Who you are, at the top of Profile (DESIGN.md, "Profile"): the hero
/// pattern of the Health pages, your name where the verdict sits, the
/// photo (66 pt, a white photo disc on its corner: tap to pick from your
/// library, never the camera) where the score sits, "Lifting since Aug
/// 2026." as the sentence, then the stats row with the records in gold.
/// At accessibility sizes the photo sits over the name.
struct ProfileHeader: View {
    /// What you call yourself; empty before you've said.
    let name: String
    /// "Aug 2026"; nil before the first workout.
    let since: String?
    /// The three numbers; empty before the first workout.
    let stats: [AheadStat]
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var big: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            identity
            if stats.isEmpty {
                Text("Your workouts, records and streak show here after your first session.")
                    .font(HealthLook.why)
                    .foregroundStyle(Sprint.faint)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                StatsRow(stats: stats)
                    .accessibilityIdentifier("profileStats")
            }
        }
    }

    private var line: String {
        if let since { return "Lifting since \(since)." }
        return name.isEmpty ? "Add your name and photo." : "Lifting with Bruut."
    }

    @ViewBuilder private var identity: some View {
        if big {
            VStack(alignment: .leading, spacing: Space.g3) {
                photoButton
                nameButton
            }
        } else {
            HealthHero(headline: HealthHeadline(text: name.isEmpty ? "You" : name), sentence: HealthSentence(line)) {
                photoButton
                    .padding(.top, -2)
            }
            .overlay(alignment: .topLeading) {
                // The name and the line edit them too.
                Color.clear
                    .contentShape(.rect)
                    .frame(maxWidth: .infinity)
                    .padding(.trailing, 84)
                    .onTapGesture { onEdit() }
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("editProfile")
        }
    }

    private var nameButton: some View {
        Button(action: onEdit) {
            VStack(alignment: .leading, spacing: 8) {
                Text(name.isEmpty ? "You" : name)
                    .wide(.profile)
                    .foregroundStyle(Color.white)
                    .accessibilityAddTraits(.isHeader)
                Text(line)
                    .font(HealthLook.why)
                    .foregroundStyle(Sprint.faint)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Edits your name and photo")
        .accessibilityIdentifier("editProfile")
    }

    /// The photo is the way in: tap it to change it.
    private var photoButton: some View {
        Button(action: onEdit) {
            ProfileAvatar(size: 66)
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "photo")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color.black)
                        .frame(width: 26, height: 26)
                        .background(Sprint.primary, in: .circle)
                        .overlay { Circle().strokeBorder(Sprint.bg, lineWidth: 3) }
                        .offset(x: 4, y: 4)
                        .dynamicTypeSize(.large)
                }
                .contentShape(.circle)
        }
        .pressFeel()
        .accessibilityLabel("Profile photo")
        .accessibilityHint("Double-tap to pick one from your library.")
        .accessibilityIdentifier("profilePhoto")
    }
}
