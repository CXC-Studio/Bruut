import SwiftUI

/// The one place for legal links and the details the policy names. While a
/// URL is nil the app shows its own copy instead of opening a page.
enum Legal {
    /// TODO(owner): the address of the hosted privacy policy, starting with
    /// "https://". The owner hosts it on their own site and hasn't given the
    /// address yet, so this is a placeholder, not a link. While it is one,
    /// `privacyURL` is nil and Settings and the paywall open the policy in
    /// the app. The same address goes in App Store Connect (App Privacy,
    /// Privacy Policy URL), which nothing in this repo can set.
    static let privacyPolicyURLString = "PLACEHOLDER-privacy-policy-url-not-set-yet"
    /// The hosted privacy policy, once there is one: nil until
    /// `privacyPolicyURLString` is a real https address.
    static let privacyURL: URL? = privacyPolicyURLString.hasPrefix("https://") ? URL(string: privacyPolicyURLString) : nil
    /// Apple's standard EULA until Bruut has its own terms.
    static let termsURL: URL? = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")

    /// Who publishes Bruut and answers for this policy.
    static let entity = "CXC Studio"
    /// Added before public launch.
    static let contactEmail: String? = nil
    /// Added before public launch.
    static let mailingAddress: String? = nil
    static let effective = "December 2026"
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

                Text("Review draft · \(Legal.effective)").tSub()
                    .padding(.horizontal, Space.g1)

                paragraph("\(Legal.entity) (\"we\", \"us\") makes Bruut, an iPhone app for strength training. This policy explains what Bruut collects, why, where it's kept, and the choices you have.")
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
            .clearsNav(else: Space.g8)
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
        return [
            PolicySection(title: "The short version", blocks: [
                .bullets([
                    "Bruut uses local storage on your iPhone for your workouts, step goals, optional logs and records from earlier versions.",
                    "We don't run a server that receives your data, and Bruut has no ads, analytics or tracking.",
                    "We never sell your data, and we never use Apple Health data for advertising, marketing or data mining.",
                    "You can erase local logs. Health records, exports and TestFlight information are managed separately.",
                ]),
            ]),
            PolicySection(title: "What Bruut uses and why", blocks: [
                .sub("Things you enter"),
                .bullets([
                    "Training and logging need no age or birth date. Your preferences are stored on this phone and shared with Bruut’s widgets. Anyone with the unlocked phone may see your entries.",
                    "Quick log keeps the exercise, reps, optional load, unit and date in a separate protected file in a folder marked for exclusion from backups. It does not request Health access or feed the training plans. The stopwatch does not save a history.",
                    "Your first name, goal, experience, schedule and equipment help personalize the plan.",
                    "If you choose a machine, its name, setup note and identifier are stored locally. The identifier links exercises and logged sets to that setup. Avoid personal details. Unassigning keeps saved profiles and history. Erase all data clears them.",
                    "Workouts: exercises, sets, reps, weights, rest times, effort ratings, notes, records and streaks, and the routines and exercises you make. Bruut uses these to pick your next weights and show your progress. It also learns the hour you usually train, to time workout reminders.",
                    "Body uses weigh-ins, body fat and measurements for trends and estimates. The calculators open on your latest weigh-in, measurements and height, and use the age, sex and training you enter. Bruut saves those details only if you tap Remember my details, and a body fat result only if you save it. It does not track food intake or set a calorie target. You can separately save strength goals.",
                    "Water: the water you log. Bruut uses it to show your daily total against your goal.",
                    "Supplements: the supplements you track, with the dose and time of day you enter and the days you tick them.",
                    "Settings: units, rest timer, sounds, haptics, coach voice, lessons marked as read, notification choices and step settings, such as your floor, paused goals, streak saves and optional goal adjustment after leg workouts.",
                ]),
                .sub("Apple Health (only what you allow)"),
                .text("You can skip Apple Health. Choose each type on Apple’s permission screen. Missing readings can mean there is no data or that access is off. Earlier permissions may apply again when you reconnect."),
                .text("Bruut reads, for the types you allow:"),
                .bullets([
                    "Steps, walking and running distance and flights climbed, to show your steps and daily activity. The Steps widgets read today's steps and distance too.",
                    "Body weight, body fat percentage and waist measurements, with the name of the app that saved them, for your trend on Body and your body numbers.",
                    "Optional height and biological sex fill in the calculators.",
                ]),
                .text("With permission, Bruut tries to save completed workouts to Apple Health, including the set count, volume and records. Only if you turn them on: the water you log (Save water to Apple Health, in Settings), and the weight, body fat and waist you log (Save to Apple Health, on Body). Turning on sync can also send earlier body entries and today’s water entries. Turning off sync stops new changes. Existing records and requests already sent may remain. Reconnecting after edits can create duplicates. Edits and deletions may fail to sync, especially if permissions change. Check each data type in Apple Health and remove any unwanted records there."),
                .text("Bruut uses these readings for the app and its widgets. Background step updates can refresh summaries shared with the widgets. Bruut does not use Health data for ads or marketing."),
                .sub("Photos"),
                .bullets([
                    "Profile photo: you can pick one from your library for your profile. It stays on your phone.",
                    "Progress photos: you can take or choose one when you log measurements. They stay in Bruut on your phone and are left out of device backups.",
                    "Photos are processed on your phone and are not uploaded.",
                ]),
                .sub("Earlier records"),
                .text("Lab results and sleep entries saved by earlier versions can remain on this phone. Bruut no longer imports lab reports or reads sleep or heart measurements. Settings includes controls to export earlier records and remove lab results. Shared copies, backups and Apple Health records are managed separately."),
                .sub("Purchases"),
                .text("This version does not offer new subscriptions. You can manage earlier subscriptions and request an App Store restore from Settings. Apple handles payment. Purchase checks use StoreKit. We never receive your card or billing details."),
                .sub("Notifications and the Lock Screen"),
                .text("Reminders, timers, Live Activities and widgets can show sets, steps, streaks or water to anyone who sees the screen. Turn them off in iOS Settings. iOS may keep old previews. A previously scheduled trial reminder may still appear after erasing data."),
            ]),
            PolicySection(title: "Where your data is stored", blocks: [
                .bullets([
                    "On your iPhone, in Bruut's own storage. Bruut's widgets and Live Activity read a small summary from that storage on the same phone.",
                    "In Apple Health, for workouts Bruut saves there, and water, weight, body fat and waist when you turn that on. That data is governed by Apple's privacy policy, and you manage it in the Health app.",
                    "Bruut does not use iCloud to store or sync your data.",
                    "iOS backups may include app data. Bruut marks the manual log folder for exclusion. Earlier backups can remain. Apple Health has its own storage and sync settings.",
                ]),
            ]),
            PolicySection(title: "What leaves your phone", blocks: [
                .text("You can send or save information using these features."),
                .bullets([
                    "Export: Settings, Your data, Export workouts creates a CSV file of your sets, with effort ratings and notes, that you can send or save wherever you pick.",
                    "Shared routines: a routine link includes the routine's name, your first name as the sender, and the lifts, sets, reps and rest. Weights are included only if you turn them on.",
                    "Copying a workout places text on the system clipboard. Instagram Stories uses the clipboard to share a card with Instagram, with a five-minute expiration. Clipboard content may be available to other apps or devices. Saving a card to Photos puts it under your Photos and sync settings.",
                    "Share cards: images of a workout, record or recap that you choose to share. They can show your weights and your first name.",
                ]),
                .text("Whatever you share goes to the people and apps you pick, under their own policies."),
                .text("During beta testing, Apple’s TestFlight collects usage, device and crash information and shares beta information with developers. Feedback and screenshots you submit can include private information. Email invitations may identify you. Review Apple’s TestFlight terms before testing and use sample data for feedback."),
            ]),
            PolicySection(title: "Sharing and selling", blocks: [
                .text("Bruut does not sell or trade personal data or share it with advertisers or data brokers. It contains no third-party advertising, analytics or tracking code. Your own exports, optional Apple services and any beta feedback are separate."),
            ]),
            PolicySection(title: "How long data is kept and how to delete it", blocks: [
                .bullets([
                    "Bruut keeps local records on this phone. Earlier versions of edited or deleted entries may remain in local recovery copies until you erase all data.",
                    "You can remove the separate set history in Quick log. Erase all data in Settings removes both histories, program, body and water logs, supplements, lab results, profile and progress photos and settings. This cannot be undone.",
                    "Exports, messages, backups and copies already shared may remain after removing the app.",
                    "Apple Health: workouts, water, weight, body fat and waist Bruut saved to Health stay there until you delete them in the Health app.",
                    "Turn off access: you can stop Bruut reading Health data, or using the camera, photos or notifications, at any time in iOS Settings, under Privacy & Security and Notifications.",
                    "Subscription: deleting your data doesn't cancel a subscription. Cancel it in iOS Settings under your Apple Account, Subscriptions.",
                ]),
                .text("Bruut cannot restore erased local logs. Previously authorized Apple Health readings may appear again when you reconnect."),
            ]),
            PolicySection(title: "Your rights", blocks: [
                .text("Depending on where you live, you may have the right to access, correct, delete or move your personal data, or to withdraw consent. You can delete local entries and manage permissions on your phone. Workout CSV excludes the separate Quick log. A contact for other requests is pending."),
            ]),
            PolicySection(title: "Security", blocks: [
                .text("Use an iPhone passcode to help protect local data. No system is perfectly secure."),
            ]),
            PolicySection(title: "Changes to this policy", blocks: [
                .text("If we change this policy, we'll update the effective date above. If the change is significant, for example adding accounts or a new service that receives your data, we'll tell you in the app before it applies."),
            ]),
        ]
    }
}
