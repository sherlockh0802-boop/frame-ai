import UIKit

/// Saves face photos ONLY inside the app sandbox (Documents/FacePhotos).
/// FacePhotoSet.localImagePath stores the RELATIVE path ("FacePhotos/<uuid>.jpg"),
/// so records survive container path changes between launches.
enum LocalPhotoStore {
    static let directoryName = "FacePhotos"

    static var directoryURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent(directoryName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Saves as JPEG and returns the relative path to store in FacePhotoSet.
    /// Phase 6: the bytes on disk are AES-GCM encrypted (SecureStorageManager)
    /// with complete file protection; decryption happens only in memory here.
    /// Files written before Phase 6 (plaintext) still load transparently.
    static func save(_ image: UIImage, quality: CGFloat = 0.92) throws -> String {
        let fileName = UUID().uuidString + ".jpg"
        let url = directoryURL.appendingPathComponent(fileName)
        guard let data = image.jpegData(compressionQuality: quality) else {
            throw NSError(domain: "LocalPhotoStore", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "画像をJPEGに変換できませんでした"])
        }
        try SecureStorageManager.writeEncrypted(data, to: url)
        return "\(directoryName)/\(fileName)"
    }

    static func load(relativePath: String) -> UIImage? {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let url = docs.appendingPathComponent(relativePath)
        guard let data = try? SecureStorageManager.readDecrypted(from: url) else { return nil }
        return UIImage(data: data)
    }

    /// Copies a stored file to a new unique name and returns its relative
    /// path, so a duplicated collection item owns its own image file.
    static func duplicate(relativePath: String) -> String? {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let source = docs.appendingPathComponent(relativePath)
        let fileName = UUID().uuidString + ".jpg"
        let destination = directoryURL.appendingPathComponent(fileName)
        do {
            try FileManager.default.copyItem(at: source, to: destination)
            return "\(directoryName)/\(fileName)"
        } catch { return nil }
    }

    static func delete(relativePath: String) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? FileManager.default.removeItem(at: docs.appendingPathComponent(relativePath))
    }
}
