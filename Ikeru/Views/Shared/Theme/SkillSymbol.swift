import IkeruCore

/// Maps a SkillType to the corresponding SF Symbol name.
func sfSymbol(for skill: SkillType) -> String {
    switch skill {
    case .reading: "book.fill"
    case .writing: "pencil.line"
    case .listening: "ear.fill"
    case .speaking: "mouth.fill"
    }
}
