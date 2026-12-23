#if IKERU_DEV_TOOLS
import Foundation
import IkeruCore
import SwiftData

/// `-mockProfile -mockJourney=N`: a learner who started from nothing and has
/// come every evening for N days. The course, the memory and the guide are the
/// real ones, played day after day, so what the app shows is what such a
/// learner would really see.
///
/// `-mockAway=9`: nothing for the last nine days. `-mockMixUp`: ぬ and め are
/// taken for each other. `-mockStubborn`: か never holds. `-mockBefore`: a
/// learner from before the guide, for whom everything is open.
@MainActor
enum JourneyFixture {
    private struct Item {
        let front: String
        let back: String
        let type: CardType
        let id = UUID()
        var state = FSRSState()
        var due: Date

        var dto: CardDTO {
            CardDTO(
                id: id, front: front, back: back, type: type, fsrsState: state, easeFactor: 2.5, interval: 0,
                dueDate: due, lapseCount: state.lapses, leechFlag: false
            )
        }
    }

    private static var hasPlayed = false

    /// - Returns: whether the days have just been played.
    static func playIfRequested(in container: ModelContainer, content: ContentRepository?) async -> Bool {
        guard !hasPlayed, let days = AppEnvironment.intArg("mockJourney"), let content,
              let profileID = ActiveProfileResolver.activeProfileID() else { return false }
        hasPlayed = true
        let context = container.mainContext
        guard let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first(where: { $0.id == profileID }),
              (try? context.fetchCount(FetchDescriptor<Card>())) == 0 else { return false }

        let path = LearningPath(
            vocabulary: await content.vocabularyByLevel(.n5), kanji: await content.kanjiByLevel(.n5),
            grammar: await content.grammarClozes(for: .n5)
        )
        let last = Date().addingTimeInterval(-86_400 * Double(AppEnvironment.intArg("mockAway") ?? 0))
        var (items, logs, memory) = play(days, along: path, now: last)
        if AppEnvironment.hasFlag("mockBefore") { memory = GuideMemory(start: .before) }
        save(items, logs, of: profile, in: context)
        StudySetStore.choose(Set(KanaGroup.allCases.filter { group in
            items.contains { $0.front == group.characters.first?.character }
        }))
        GuideMemoryStore().save(memory, for: profileID)
        for point in await content.grammarClozes(for: .n5) where items.contains(where: { $0.front == point.name && $0.state.reps > 0 }) {
            GrammarReadLog.markRead(point.pointID, by: profileID)
        }
        return true
    }

    // MARK: - The days

    private static func play(
        _ days: Int, along path: LearningPath, now: Date
    ) -> (items: [Item], logs: [ReviewLogDTO], memory: GuideMemory) {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -days, to: now) ?? now
        var memory = GuideMemory(start: .fromZero, now: start)
        var items: [Item] = [], logs: [ReviewLogDTO] = []
        // A little luck, always the same.
        var luck = SystemlessGenerator(state: 7)

        func plant(_ batch: LearningPath.Batch, at moment: Date) {
            items += batch.kana.flatMap(\.characters).map { Item(front: $0.character, back: $0.romaji, type: .vocabulary, due: moment) }
            items += batch.kanji.map {
                Item(front: $0.character, back: batch.readings[$0.character] ?? "", type: .kanji, due: moment)
            }
            items += batch.words.map { Item(front: $0.word, back: $0.meaning, type: .vocabulary, due: moment) }
            if let point = batch.grammar {
                items.append(Item(front: point.name, back: point.title, type: .grammar, due: moment))
            }
            memory.planted = memory.plantedToday(moment) + 1
            memory.plantedOn = moment
        }
        func portrait(_ moment: Date) -> LearnerPortrait {
            LearnerPortrait(cards: items.map(\.dto), reviews: logs, now: moment)
        }
        func look(_ moment: Date) -> (view: GuideView, learner: LearnerPortrait) {
            let learner = portrait(moment)
            let look = Guide.look(at: learner, memory: memory, now: moment)
            memory = look.memory
            return (look.view, learner)
        }
        func answer(_ index: Int, _ grade: Grade, at moment: Date) {
            items[index].state = FSRSService.schedule(state: items[index].state, grade: grade, now: moment)
            items[index].due = FSRSService.dueDate(for: items[index].state, desiredRetention: 0.9, now: moment)
            logs.append(ReviewLogDTO(
                id: UUID(), cardId: items[index].id, cardType: items[index].type, timestamp: moment, grade: grade,
                responseTimeMs: 2_400
            ))
        }

        // The first minute: the vowels, and あ is learnt.
        plant(path.next(after: LearningPath.Met()), at: start)
        answer(0, .good, at: start)
        guard days > 0 else { return (items, logs, memory) }

        for offset in 0..<days {
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { continue }
            var moment = offset == 0 ? start : calendar.date(bySettingHour: 19, minute: 10, second: 0, of: day) ?? day
            moment = min(moment, now)
            let seen = look(moment)
            if seen.learner.waiting == 0, memory.plantedToday(moment) < Guide.batches(seen.view.pace) {
                plant(path.next(after: LearningPath.Met(cards: items.map(\.dto))), at: moment)
            }
            let due = items.indices.filter { items[$0].state.reps > 0 && items[$0].due <= moment }
            let new = items.indices.filter { items[$0].state.reps == 0 }.prefix(DefaultSessionPlanner.guidedNewCap)
            let first = moment
            for index in due + new {
                moment.addTimeInterval(8)
                let isMissed = luck.next() % 100 < 7
                if isMissed {
                    answer(index, .again, at: moment)
                    moment.addTimeInterval(8)
                }
                answer(index, luck.next() % 4 == 0 ? .easy : .good, at: moment)
            }
            memory.sessions = Array((memory.sessions + [
                .init(date: moment, minutes: moment.timeIntervalSince(first) / 60, wasCut: false)
            ]).suffix(10))
            // Asked one evening, answered the next.
            if memory.interest == nil, look(moment).view.offer == .interest, offset + 1 < days {
                memory.grant(.interest(.travel), minutes: Guide.usualMinutes, on: moment)
            }
            // What opened is looked at, then used now and then.
            if let arrival = look(moment).view.arrival {
                memory.presented.insert(arrival)
                memory.visit(arrival, on: moment)
            }
            for (place, every) in [(InterfacePlace.garden, 1), (.words, 2), (.sakura, 6), (.grammar, 5), (.texts, 5)]
            where memory.opened[place] != nil && offset % every == 0 {
                memory.visit(place, on: moment)
            }
            // Every short lesson came with the session that needed it.
            let isNew = Set(new.map { items[$0].front })
            for lesson in BasicsLesson.allCases {
                let cards = items.filter { isNew.contains($0.front) }.map(\.dto)
                if BasicsLesson.due(for: cards, learner: seen.learner, memory: memory) == lesson {
                    memory.lessons.insert(lesson.rawValue)
                }
            }
        }
        // Mistakes of these last evenings, for the offers that answer them.
        let missed = (AppEnvironment.hasFlag("mockMixUp") ? ["ぬ", "め"] : []) + (AppEnvironment.hasFlag("mockStubborn") ? ["か"] : [])
        for evening in 1...3 {
            for sign in missed {
                guard let index = items.firstIndex(where: { $0.front == sign && $0.state.reps > 0 }) else { continue }
                answer(index, .again, at: now.addingTimeInterval(-86_400 * Double(evening) + 60))
            }
        }
        return (items, logs, memory)
    }

    private static func save(_ items: [Item], _ logs: [ReviewLogDTO], of profile: UserProfile, in context: ModelContext) {
        var cards: [UUID: Card] = [:]
        for item in items {
            let card = Card(
                front: item.front, back: item.back, type: item.type, fsrsState: item.state, dueDate: item.due,
                lapseCount: item.state.lapses
            )
            card.profile = profile
            context.insert(card)
            cards[item.id] = card
        }
        for log in logs {
            guard let card = log.cardId.flatMap({ cards[$0] }) else { continue }
            context.insert(ReviewLog(
                card: card, grade: log.grade, responseTimeMs: log.responseTimeMs, timestamp: log.timestamp
            ))
        }
        profile.rpgState?.totalReviewsCompleted = logs.count
        try? context.save()
    }

    /// The same numbers at every launch.
    private struct SystemlessGenerator {
        var state: UInt64

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state >> 33
        }
    }
}
#endif
