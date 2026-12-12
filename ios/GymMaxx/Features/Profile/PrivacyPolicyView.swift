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

                paragraph("\(Legal.entity) (\"we\", \"us\") makes Bruut, an iPhone app for lifting and recovery. This policy explains what Bruut collects, why, where it's kept, and the choices you have.")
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
                    "Your workouts, health readings and lab results are stored on your iPhone, not on our servers.",
                    "We don't run a server that receives your data, and Bruut has no ads, analytics or tracking.",
                    "We never sell your data, and we never use Apple Health data for advertising, marketing or data mining.",
                    "You can delete everything Bruut keeps at any time.",
                ]),
            ]),
            PolicySection(title: "What Bruut uses and why", blocks: [
                .sub("Things you enter"),
                .bullets([
                    "Profile and plan: your first name, goal, training experience, days per week, the kind of gym you train in, and your equipment and plates. Bruut uses these to build and adjust your program.",
                    "Workouts: exercises, sets, reps, weights, rest times, effort ratings, notes, records and streaks, and the routines and exercises you make. Bruut uses these to pick your next weights and show your progress. It also learns the hour you usually train, to time workout reminders.",
                    "Body: the weigh-ins, body fat and tape measurements you log, your goal weight, and the body goal and calorie and macro targets you set. Bruut uses these for your trend and your body numbers.",
                    "Water: the water you log. Bruut uses it to show your daily total against your goal.",
                    "Supplements: the supplements you track, with the dose and time of day you enter and the days you tick them.",
                    "Settings: units, rest timer, sounds, haptics, coach voice, notification choices and step settings, such as your step floor and sick mode.",
                ]),
                .sub("Apple Health (only what you allow)"),
                .text("Bruut asks for Apple Health access, and you choose each type on Apple's permission screen. Bruut works without it."),
                .text("Bruut reads, for the types you allow:"),
                .bullets([
                    "Sleep (with sleep stages when a watch records them), heart rate variability and resting heart rate, to show your sleep, to work out readiness, which can ease a workout or suggest rest, and to trim the step goal after a short night.",
                    "Steps, walking and running distance, flights climbed and active energy, to show your steps and daily activity. The Steps widgets read today's steps and distance too.",
                    "Body weight, body fat percentage and waist measurements, with the name of the app that saved them, for your trend on Body and your body numbers.",
                    "Height, date of birth, sex and dietary energy other apps saved, to work out your maintenance calories, targets and strength scores.",
                ]),
                .text("Bruut's request also lists workouts, but Bruut doesn't read workouts from Apple Health."),
                .text("Bruut writes: each workout you finish, with its number of sets, volume and records, so it counts in Apple's Fitness app. Only if you turn them on: the water you log (Save water to Apple Health, in Settings), and the weight, body fat and waist you log (Save to Apple Health, on Body). If you change or delete one of those entries in Bruut, Bruut changes or removes its copy in Apple Health."),
                .text("Health data Bruut reads is used only to run these features inside the app. It is never shared with anyone, never used for ads or marketing, and never stored in iCloud by Bruut."),
                .sub("Photos"),
                .bullets([
                    "Lab reports: you can pick a photo or a PDF of a lab report. Bruut reads the text on your phone (using Apple's on-device text recognition) and shows the values for you to confirm.",
                    "Profile photo: you can pick one from your library for your profile. It stays on your phone.",
                    "Photos are processed on your phone and are not uploaded.",
                ]),
                .sub("Lab results"),
                .text("If you import a lab report, Bruut stores the marker names, values, units and reference ranges you confirm, the date you added it and, for a PDF, its file name, and shows them back to you. Bruut doesn't say what a result means. They are saved in a protected file on your phone that iOS keeps encrypted while your phone is locked, and that file is left out of iCloud and computer backups."),
                .sub("Purchases"),
                .text("Any subscription, such as Bruut Pro, is sold through the App Store, and Apple handles payment. Bruut checks on your phone whether a subscription is active. We never receive your card or billing details."),
                .sub("Notifications and the Lock Screen"),
                .text("Rest timer alarms, reminders and Live Activities are scheduled on your phone. Notifications, the rest timer Live Activity and widgets can show things like your next set, readiness, streak, steps and water on your Lock Screen and Home Screen, where anyone holding your phone can see them. You can turn these off in iOS Settings."),
            ]),
            PolicySection(title: "Where your data is stored", blocks: [
                .bullets([
                    "On your iPhone, in Bruut's own storage. Bruut's widgets and Live Activity read a small summary from that storage on the same phone.",
                    "In Apple Health, for workouts Bruut saves there, and water, weight, body fat and waist when you turn that on. That data is governed by Apple's privacy policy, and you manage it in the Health app.",
                    "Bruut does not use iCloud to store or sync your data.",
                    "If you back up your iPhone to iCloud or a computer, that backup includes what Bruut stores on the phone, except lab results, which are left out.",
                ]),
            ]),
            PolicySection(title: "What leaves your phone", blocks: [
                .text("Nothing leaves automatically. Data leaves only when you choose to send it:"),
                .bullets([
                    "Export: Settings, Your data, Export workouts creates a CSV file of your sets, with effort ratings and notes, that you can send or save wherever you pick.",
                    "Shared routines: a routine link includes the routine's name, your first name as the sender, and the lifts, sets, reps and rest. Weights are included only if you turn them on.",
                    "Share cards: images of a workout, record or recap that you choose to share. They can show your weights and your first name.",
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
                    "Delete in the app: Settings, Erase all data erases your workouts, program, body and water logs, supplements, lab results, profile photo and settings from the phone. This can't be undone.",
                    "Delete the app: removing Bruut from your phone removes everything Bruut stored on it.",
                    "Apple Health: workouts, water, weight, body fat and waist Bruut saved to Health stay there until you delete them in the Health app.",
                    "Turn off access: you can stop Bruut reading Health data, or using photos or notifications, at any time in iOS Settings, under Privacy & Security and Notifications.",
                    "Subscription: deleting your data doesn't cancel a subscription. Cancel it in iOS Settings under your Apple Account, Subscriptions.",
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
