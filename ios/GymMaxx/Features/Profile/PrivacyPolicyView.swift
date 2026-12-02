import SwiftUI

/// The one place for legal links and the details the policy names. While a
/// URL is nil the app shows its own copy instead of opening a page.
enum Legal {
    /// The hosted privacy policy, once there is one.
    static let privacyURL: URL? = nil
    /// Apple's standard EULA until Bruut has its own terms.
    static let termsURL: URL? = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")

    static let entity = "Bruut"
    /// Added before public launch.
    static let contactEmail: String? = nil
    /// Added before public launch.
    static let mailingAddress: String? = nil
    static let effective = "December 2026"
    static let minimumAge = 13
}

/// The privacy policy, in the app: one board per section under the inline
/// title. Pushed from Settings, or shown as a sheet from the paywall, where
/// there's no nav bar, so it draws its own title and close button.
struct PrivacyPolicyView: View {
    /// Set when shown as a sheet, so there's a way out.
    var onClose: (() -> Void)? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.g3) {
                if let onClose {
                    HStack(alignment: .center, spacing: Space.g3) {
                        Text("Privacy Policy")
                            .font(.displaySection)
                            .textCase(.uppercase)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: Space.g2)
                        IconButton(systemName: "xmark", label: "Close", action: onClose)
                            .accessibilityIdentifier("privacyClose")
                    }
                    .frame(minHeight: 44)
                    .padding(.top, Space.g4)
                }

                Text("Effective \(Legal.effective)").tSub()
                    .padding(.horizontal, Space.g1)

                paragraph("\(Legal.entity) (\"we\", \"us\") makes Bruut, an iPhone and Apple Watch app for lifting, food and recovery. This policy explains what Bruut collects, why, where it's kept, and the choices you have.")
                    .padding(.horizontal, Space.g1)
                    .padding(.bottom, Space.g1)

                ForEach(sections) { section in
                    board(section.title) {
                        ForEach(Array(section.blocks.enumerated()), id: \.offset) { _, block in
                            blockView(block)
                        }
                    }
                }

                board("Contact us") {
                    paragraph(Legal.entity)
                    if let address = Legal.mailingAddress { paragraph(address) }
                    if let email = Legal.contactEmail {
                        paragraph(email)
                    } else {
                        paragraph("Contact details are added before public launch.")
                    }
                }
            }
            .sprintScreen()
            .padding(.top, Space.g1)
            .padding(.bottom, Space.g8)
        }
        .scrollIndicators(.hidden)
        .bruutBackground()
        .navigationTitle("Privacy Policy")
        .toolbarVisibility(.visible, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("privacyPolicyView")
    }

    /// One section: its title as the board's tag, the text on the inset.
    private func board<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardHeader {
                Text(title)
                    .boardTag()
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
            } trailing: {
                EmptyView()
            }
            VStack(alignment: .leading, spacing: Space.g3) {
                content()
            }
            .padding(14)
        }
        .boardCard()
    }

    // MARK: Pieces

    private enum Block {
        case text(String)
        case sub(String)
        case bullets([String])
    }

    private struct PolicySection: Identifiable {
        let title: String
        let blocks: [Block]
        var id: String { title }
    }

    @ViewBuilder private func blockView(_ block: Block) -> some View {
        switch block {
        case .text(let text):
            paragraph(text)
        case .sub(let title):
            Text(title).font(.headline).foregroundStyle(Color.white)
                .padding(.top, Space.g1)
                .accessibilityAddTraits(.isHeader)
        case .bullets(let items):
            VStack(alignment: .leading, spacing: Space.g2) {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .firstTextBaseline, spacing: Space.g2) {
                        Text("•").font(.body.weight(.bold)).foregroundStyle(.white)
                            .accessibilityHidden(true)
                        Text(item).font(.body).foregroundStyle(Sprint.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
    }

    private func paragraph(_ text: String) -> some View {
        Text(text).font(.body).foregroundStyle(Sprint.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Text

    private var sections: [PolicySection] {
        [
            PolicySection(title: "The short version", blocks: [
                .bullets([
                    "Your workouts, food, health readings and lab results are stored on your iPhone, not on our servers.",
                    "We don't run a server that receives your data, and Bruut has no ads, analytics or tracking.",
                    "We never sell your data, and we never use Apple Health data for advertising, marketing or data mining.",
                    "You can delete everything Bruut keeps at any time.",
                ]),
            ]),
            PolicySection(title: "What Bruut uses and why", blocks: [
                .sub("Things you enter"),
                .bullets([
                    "Profile and plan: your first name, goal, training experience, days per week, session length, the kind of gym you train in, your equipment and plates, and your starting lifts. Bruut uses these to build and adjust your program.",
                    "Workouts: exercises, sets, reps, weights, rest times, effort ratings, records and streaks. Bruut uses these to pick your next weights and show your progress.",
                    "Food and water: foods you log with calories and protein, and water. Bruut uses these to show your daily totals against your targets.",
                    "Supplements: the supplements you choose to track.",
                    "Settings: units, rest timer, sounds, haptics, coach voice and notification choices.",
                ]),
                .sub("Apple Health (only what you allow)"),
                .text("Bruut asks for Apple Health access, and you choose each type on Apple's permission screen. Bruut works without it."),
                .text("Bruut reads:"),
                .bullets([
                    "Body weight, height, body fat percentage, date of birth and sex, to work out your body numbers, calorie targets and strength scores.",
                    "Steps, walking and running distance, flights climbed and active energy, to show your steps and daily activity.",
                    "Dietary energy and protein, and meals other apps saved to Health, to total your food.",
                    "Sleep, heart rate variability, resting heart rate and past workouts, to estimate your recovery and suggest how hard to train.",
                ]),
                .text("Bruut writes: your finished workouts, so they count in Apple's Fitness app, and the water you log, only if you turn on Save water to Apple Health in Settings."),
                .text("Health data Bruut reads is used only to run these features inside the app. It is never shared with anyone, never used for ads or marketing, and never stored in iCloud by Bruut."),
                .sub("Camera and photos"),
                .bullets([
                    "Barcode scanning and meal photos: the camera reads a food barcode or takes a photo of your meal so you can log it. You always confirm the result before anything is saved.",
                    "Lab reports: you can pick a photo or PDF of a lab report. Bruut reads the text on your phone (using Apple's on-device text recognition) and shows the values for you to confirm.",
                    "Photos are processed on your phone and are not uploaded.",
                ]),
                .sub("Lab results"),
                .text("If you import a lab report, Bruut stores the marker names, values, units and reference ranges you confirm, so it can explain them in lifting terms. They are saved in a protected file on your phone that iOS keeps encrypted while your phone is locked, and that file is left out of iCloud and computer backups."),
                .sub("Purchases"),
                .text("Bruut Pro is sold through the App Store. Apple handles payment. We receive only whether your subscription is active, never your card or billing details."),
                .sub("Notifications and the Lock Screen"),
                .text("Rest timer alarms, reminders and Live Activities are scheduled on your phone. The rest timer Live Activity and widgets can show things like your next set, readiness, streak and steps on your Lock Screen and Home Screen, where anyone holding your phone can see them. You can turn these off in iOS Settings."),
            ]),
            PolicySection(title: "Where your data is stored", blocks: [
                .bullets([
                    "On your iPhone, in Bruut's own storage. Bruut's widgets and Live Activity read a small summary from that storage on the same phone.",
                    "On your Apple Watch, the Bruut Watch app keeps the workout you log there on the watch. It doesn't sync with the phone yet.",
                    "In Apple Health, for workouts Bruut saves there, and water when you turn that on. That data is governed by Apple's privacy policy, and you manage it in the Health app.",
                    "Bruut does not use iCloud to store or sync your data.",
                ]),
            ]),
            PolicySection(title: "What leaves your phone", blocks: [
                .text("Nothing leaves automatically. Data leaves only when you choose to send it:"),
                .bullets([
                    "Export: Settings, Your data, Export workouts creates a CSV file you can send or save wherever you pick.",
                    "Shared routines: a routine link includes the routine's name, your first name as the sender, and the lifts, sets, reps and rest. Weights are included only if you turn them on.",
                    "Share cards: images of a workout or record that you choose to share.",
                ]),
                .text("Whatever you share goes to the people and apps you pick, under their own policies."),
                .text("TestFlight: while Bruut is in beta, Apple's TestFlight may share with us the feedback, screenshots and crash reports you choose to send, basic device details, and your name and email if we invited you by email. We use these only to fix and improve Bruut."),
            ]),
            PolicySection(title: "Sharing and selling", blocks: [
                .text("We don't sell, rent or trade your personal data. We don't share it with advertisers, data brokers or anyone else. Bruut contains no third-party advertising, analytics or tracking code. We may disclose information only if the law requires it, and because your data lives on your phone, we usually have nothing to disclose."),
            ]),
            PolicySection(title: "How long data is kept and how to delete it", blocks: [
                .bullets([
                    "Bruut keeps your data on your phone until you delete it.",
                    "Delete in the app: Settings, Erase all data erases your workouts, program, lab results and settings from the phone. This can't be undone.",
                    "Delete the app: removing Bruut from your phone removes everything Bruut stored on it.",
                    "Apple Health: workouts and water Bruut saved to Health stay there until you delete them in the Health app.",
                    "Turn off access: you can stop Bruut reading Health data, or using the camera, photos or notifications, at any time in iOS Settings, under Privacy & Security and Notifications.",
                    "Subscription: deleting your data doesn't cancel Bruut Pro. Cancel it in iOS Settings under your Apple Account, Subscriptions.",
                ]),
                .text("Because we don't keep copies, we can't restore data you delete."),
            ]),
            PolicySection(title: "Your rights", blocks: [
                .text("Depending on where you live, you may have the right to access, correct, delete or move your personal data, or to withdraw consent. Since Bruut keeps your data on your phone, you can do all of this yourself in the app and in iOS Settings. If you have a question or a request, contact us below."),
            ]),
            PolicySection(title: "Children", blocks: [
                .text("Bruut is not meant for children under \(Legal.minimumAge), and we don't knowingly collect data from them. If you believe a child has used Bruut, contact us and we'll help remove it."),
            ]),
            PolicySection(title: "Security", blocks: [
                .text("Your data is protected by your iPhone's passcode and encryption. Imported lab results get iOS's strongest file protection. No system is perfectly secure, so keep your phone's passcode on."),
            ]),
            PolicySection(title: "Changes to this policy", blocks: [
                .text("If we change this policy, we'll update the effective date above. If the change is significant, for example adding accounts or a new service that receives your data, we'll tell you in the app before it applies."),
            ]),
        ]
    }
}
