import Foundation

struct Folder: Identifiable, Codable, Hashable {
    let id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date

    init(id: UUID = UUID(), name: String = "New Folder") {
        self.id = id
        self.name = name
        self.createdAt = Date()
        self.modifiedAt = Date()
    }

    mutating func rename(to newName: String) {
        name = newName
        modifiedAt = Date()
    }
}

extension Folder {
    static let sampleFolder = Folder(name: "My Notes")
}
