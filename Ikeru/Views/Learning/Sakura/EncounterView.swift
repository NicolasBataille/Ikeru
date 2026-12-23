import IkeruCore
import SwiftUI

/// A place in Japan, with Sakura in it or not. She blinks now and then, and
/// her mouth moves while she speaks; with Reduce Motion she keeps still.
struct EncounterView: View {
    var picture: EncounterPicture
    /// True while her voice is heard.
    var isTalking = false
    var grain: CGFloat = 2

    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBlinking = false
    @State private var isMouthOpen = false
    @State private var press = EncounterPress()

    var body: some View {
        GeometryReader { proxy in
            let cell = GrainScale.cell(grain, displayScale: displayScale)
            let columns = Int((proxy.size.width / cell).rounded(.up)), rows = Int((proxy.size.height / cell).rounded(.up))
            if let image = press.image(shown, columns, rows) {
                Image(grain: image)
                    .resizable()
                    .frame(width: CGFloat(columns) * cell, height: CGFloat(rows) * cell)
            }
        }
        .clipped()
        .accessibilityHidden(true)
        .task(id: picture.mood == nil || reduceMotion) { await blink() }
        .task(id: isTalking) { await talk() }
    }

    private var shown: EncounterPicture {
        var shown = picture
        shown.isBlinking = isBlinking
        shown.isSpeaking = isTalking && (isMouthOpen || reduceMotion)
        return shown
    }

    private func blink() async {
        guard picture.mood != nil, !reduceMotion else { return isBlinking = false }
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(Double.random(in: 2.4...5.6)))
            guard !Task.isCancelled else { return }
            isBlinking = true
            try? await Task.sleep(for: .milliseconds(130))
            isBlinking = false
        }
    }

    private func talk() async {
        isMouthOpen = false
        guard isTalking, !reduceMotion else { return }
        while !Task.isCancelled {
            isMouthOpen.toggle()
            try? await Task.sleep(for: .milliseconds(isMouthOpen ? 150 : 110))
        }
        isMouthOpen = false
    }
}

/// Keeps the last few pictures: a blink goes back and forth between two.
@MainActor
private final class EncounterPress {
    private struct Key: Hashable {
        let picture: EncounterPicture
        let columns: Int
        let rows: Int
    }

    private var made: [Key: CGImage] = [:]

    func image(_ picture: EncounterPicture, _ columns: Int, _ rows: Int) -> CGImage? {
        let key = Key(picture: picture, columns: columns, rows: rows)
        if let known = made[key] { return known }
        guard let image = picture.image(width: columns, height: rows) else { return nil }
        if made.count > 8 { made.removeAll() }
        made[key] = image
        return image
    }
}

extension GuidedTalk {
    /// Where it happens, at its own hour and in its own season.
    func picture(mood: EncounterPicture.Mood? = nil, fade: Double = 0) -> EncounterPicture {
        var picture = EncounterPicture(place: place, hour: hour, month: month, mood: mood)
        picture.fade = fade
        return picture
    }

    /// The conversations of the bundle.
    static let library: [GuidedTalk] = {
        guard let url = Bundle.main.url(forResource: "talks", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? GuidedTalkLibrary.decode(data)) ?? []
    }()
}

/// Which conversations have been finished, per profile.
enum GuidedTalkJournal {
    private static var key: String { key(for: ActiveProfileResolver.activeProfileID()) }
    private static func key(for profile: UUID?) -> String { "ikeru.talks.done.\(profile?.uuidString ?? "")" }

    static var done: Set<String> { Set(UserDefaults.standard.stringArray(forKey: key) ?? []) }

    static func clear(profileID: UUID) { UserDefaults.standard.removeObject(forKey: key(for: profileID)) }

    static func markDone(_ id: String) {
        UserDefaults.standard.set(done.union([id]).sorted(), forKey: key)
    }
}
