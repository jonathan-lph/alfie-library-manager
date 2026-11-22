import CoreTransferable
import Foundation

/// What can be dragged inside the app: a tag, or one or more media items. Dropping either onto Queue adds it.
///
/// Carried as a prefixed string so no custom type has to be declared in Info.plist; anything else dropped
/// as text fails to import and is ignored.
enum CatalogueDrag: Hashable, Transferable {
    case tag(UUID)
    case media([UUID])

    private static let prefix = "media-catalogue:"

    var encoded: String {
        switch self {
        case .tag(let id): return Self.prefix + "tag:" + id.uuidString
        case .media(let ids): return Self.prefix + "media:" + ids.map(\.uuidString).joined(separator: ",")
        }
    }

    init(encoded: String) throws {
        guard encoded.hasPrefix(Self.prefix) else { throw CocoaError(.coderReadCorrupt) }
        let body = encoded.dropFirst(Self.prefix.count)
        if body.hasPrefix("tag:"), let id = UUID(uuidString: String(body.dropFirst(4))) {
            self = .tag(id)
        } else if body.hasPrefix("media:") {
            let ids = body.dropFirst(6).split(separator: ",").compactMap { UUID(uuidString: String($0)) }
            guard !ids.isEmpty else { throw CocoaError(.coderReadCorrupt) }
            self = .media(ids)
        } else {
            throw CocoaError(.coderReadCorrupt)
        }
    }

    static var transferRepresentation: some TransferRepresentation {
        ProxyRepresentation(exporting: \.encoded, importing: { try CatalogueDrag(encoded: $0) })
    }

    var tagID: UUID? {
        if case .tag(let id) = self { return id }
        return nil
    }
}
