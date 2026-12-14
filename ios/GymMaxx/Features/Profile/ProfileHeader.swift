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

enum ProfileStyle {
    static let page = Sprint.bg
    static let card = Sprint.s1
    static let raised = Color(red: 18/255, green: 18/255, blue: 20/255)
    static let edge = Sprint.line
    static let gold = Sprint.gold

    static let metric = scaled(16)
    static let heading = scaled(20)
    static let title = scaled(22)
    static let identity = scaled(28)

    private static func scaled(_ size: CGFloat) -> Font {
        .custom(AheadFont.bold, size: size, relativeTo: .headline)
    }
}

extension View {
    func profileLine() -> some View {
        anchorPreference(key: HomeLineBounds.self, value: .bounds) { [$0] }
    }
}

struct ProfilePanel<Content: View>: View {
    let title: String
    var raised = false
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title.uppercased())
                .font(.system(.caption2, weight: .bold)).tracking(1)
                .foregroundStyle(Sprint.muted)
                .accessibilityAddTraits(.isHeader)
                .profileLine()
                .padding(.bottom, 4)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(raised ? ProfileStyle.raised : ProfileStyle.card, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(ProfileStyle.edge, lineWidth: 1) }
    }
}

struct ProfileRow: View {
    let icon: String
    let title: String
    let detail: String
    var value: String?
    var divider = true
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.headline)
                .frame(width: 40, height: 40)
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(ProfileStyle.edge) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold)).profileLine()
                if !detail.isEmpty { Text(detail).font(.caption.weight(.medium)).foregroundStyle(Sprint.muted).profileLine() }
                if size.isAccessibilitySize, let value { Text(value).font(.subheadline.bold()) }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if !size.isAccessibilitySize, let value { Text(value).font(ProfileStyle.metric) }
            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(Sprint.faint)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 62)
        .contentShape(.rect)
        .overlay(alignment: .bottom) { if divider { Divider() } }
        .accessibilityElement(children: .combine)
    }
}

struct ProfileHeader: View {
    let name: String
    let since: Date?
    let workouts: Int
    let records: Int
    let onEdit: () -> Void
    @Environment(\.dynamicTypeSize) private var size
    var body: some View {
        let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            Button(action: onEdit) { ProfileAvatar(size: 56) }
                .accessibilityLabel("Edit profile photo")
                .accessibilityIdentifier("profilePhoto")
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(name.isEmpty ? "You" : name)
                        .font(ProfileStyle.identity)
                        .accessibilityAddTraits(.isHeader)
                    NavigationLink { SettingsView(section: .subscriptions) } label: {
                        Text(Store.shared.isPro ? "PLUS" : "FREE")
                            .font(.caption2.bold()).tracking(1)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .overlay { Capsule().strokeBorder(ProfileStyle.edge) }
                            .frame(minHeight: 44)
                    }
                    .accessibilityHint("Opens plan settings")
                }
                if let since {
                    let count = records == 1 ? "1 record" : "\(records) records"
                    let sessions = workouts == 1 ? "1 workout" : "\(workouts) workouts"
                    Text("\(sessions) · \(Text(count).bold().foregroundStyle(ProfileStyle.gold)) · since \(Day.header(since))")
                        .font(.caption.weight(.medium)).foregroundStyle(Sprint.muted)
                        .accessibilityIdentifier("profileStats")
                } else {
                    Text("Your first workout starts your history.").font(.caption).foregroundStyle(Sprint.muted)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button("Edit", action: onEdit)
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 44, minHeight: 44)
                .accessibilityIdentifier("editProfile")
        }.buttonStyle(.plain)
    }
}
