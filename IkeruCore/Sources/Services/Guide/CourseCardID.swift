import CryptoKit
import Foundation

/// The name of a card of the course: the same on every phone of a learner, and
/// never the same for two learners.
enum CourseCardID {
    /// - Parameter turn: how many times it was deleted before.
    static func make(profile: UUID?, type: CardType, front: String, turn: Int = 0) -> UUID {
        let name = "ikeru.course|\(profile?.uuidString ?? "")|\(type.rawValue)|\(front)|\(turn)"
        var bytes = Array(SHA256.hash(data: Data(name.utf8)).prefix(16))
        // A name-based UUID says so in its version and variant.
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}
