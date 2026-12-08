import Foundation

/// The models and templates that ship inside the app (`App/Fis/Starter/`,
/// built by `Samples/make_starter_content.py`), so a student can try placing
/// things and building a hunt before they have any files of their own.
/// Every model has a redistributable licence and carries its credit.
public struct StarterCatalogue: Decodable, Sendable {
    public enum Category: String, Decodable, Sendable, CaseIterable {
        case hunt, art, product, animated
    }

    public struct Model: Decodable, Sendable, Hashable, Identifiable {
        public var id: String
        public var name: String
        public var category: Category
        /// Paths relative to the catalogue's folder.
        public var file: String
        public var thumbnail: String
        public var animated: Bool
        /// Real size in metres: width, height, depth.
        public var sizeM: [Double]
        public var altText: String
        public var credit: Credit
    }

    public struct Template: Decodable, Sendable, Hashable, Identifiable {
        public var id: String
        public var title: String
        public var summary: String
        public var systemImage: String
        /// A packed `.arhunt`, relative to the catalogue's folder.
        public var file: String
    }

    public static let fileName = "catalogue.json"

    public var version: Int
    public var models: [Model]
    public var templates: [Template]

    public static func load(from directory: URL) throws -> StarterCatalogue {
        try JSONDecoder().decode(StarterCatalogue.self,
                                 from: Data(contentsOf: directory.appendingPathComponent(fileName)))
    }

    public func models(in category: Category) -> [Model] { models.filter { $0.category == category } }
}

extension ExperienceBundle {
    /// Unpacks a template `.arhunt` into `parent` as a new experience of the
    /// author's own: a fresh id, their name and today's date, so it never
    /// replaces an earlier copy of the same template.
    public static func instantiate(template archive: URL, into parent: URL, author: String,
                                   now: Date = Date()) throws -> ExperienceBundle {
        let fm = FileManager.default
        let staging = parent.appendingPathComponent(".template-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: staging) }
        let unpacked = try unpack(archive, into: staging)
        var x = unpacked.experience
        x.id = UUID().uuidString
        x.author = author
        x.created = ISO8601.string(from: now)
        let dest = parent.appendingPathComponent(folderName(for: x), isDirectory: true)
        try fm.moveItem(at: unpacked.folder, to: dest)
        var b = try open(folder: dest)
        b.experience = x
        try b.save()
        return b
    }
}
