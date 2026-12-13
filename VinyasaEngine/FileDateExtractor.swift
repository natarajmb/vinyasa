import AVFoundation
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Extracts the most accurate capture/creation date for images (JPEG, TIFF, PNG, HEIC, RAW),
/// videos (MOV, MP4, M4V, etc.), and generic files, falling back to the filesystem modification date.
nonisolated public struct FileDateExtractor: Sendable {
    public enum ExtractionError: Error, LocalizedError, Sendable {
        case unreadableFile(URL, String)

        public var errorDescription: String? {
            switch self {
            case .unreadableFile(let url, let message):
                "Could not read date metadata for '\(url.lastPathComponent)': \(message)"
            }
        }
    }

    /// Time zone used when an EXIF timestamp does not include an explicit UTC offset tag.
    public let defaultTimeZone: TimeZone

    /// QuickTime/MP4 containers encode an unset creation date as 1904-01-01 00:00:00 UTC.
    private static let quickTimeZeroEpoch = Date(timeIntervalSince1970: -2_082_844_800)

    /// Common camera RAW and modern image extensions for fallback detection when the system UTI is generic.
    private static let knownImageExtensions: Set<String> = [
        "jpg", "jpeg", "jpe", "tif", "tiff", "png", "heic", "heif", "hif", "webp", "avif",
        "dng", "cr2", "cr3", "crw", "nef", "nrw", "arw", "srf", "sr2", "raf", "orf",
        "rw2", "pef", "srw", "iiq", "3fr", "fff", "erf", "kdc", "dcr", "x3f", "mrw", "rwl"
    ]

    private static let knownVideoExtensions: Set<String> = [
        "mov", "mp4", "m4v", "3gp", "3g2", "avi", "mkv", "mts", "m2ts", "mpg", "mpeg", "wmv"
    ]

    public init(defaultTimeZone: TimeZone = .current) {
        self.defaultTimeZone = defaultTimeZone
    }

    /// Extracts the date to use for organizing `url`.
    ///
    /// - Parameters:
    ///   - url: The file or directory URL.
    ///   - useEmbeddedMediaDates: When `true`, attempts to read EXIF/image or video container dates
    ///     before falling back to the filesystem modification date. Pass `false` for preserved folders.
    public func extractDate(for url: URL, useEmbeddedMediaDates: Bool = true) async throws -> ExtractedDate {
        if useEmbeddedMediaDates {
            let mediaKind = classifyMedia(for: url)
            switch mediaKind {
            case .image:
                if let imageDate = extractImageDate(from: url) {
                    return ExtractedDate(date: imageDate, source: .exifImageMetadata)
                }
            case .video:
                if let videoDate = await extractVideoDate(from: url) {
                    return ExtractedDate(date: videoDate, source: .videoMetadata)
                }
            case .other:
                break
            }
        }

        let modificationDate = try readFileModificationDate(for: url)
        return ExtractedDate(date: modificationDate, source: .fileModificationDate)
    }

    // MARK: - Media Classification

    private enum MediaKind {
        case image
        case video
        case other
    }

    private func classifyMedia(for url: URL) -> MediaKind {
        let ext = url.pathExtension.lowercased()
        let contentType = (try? url.resourceValues(forKeys: [.contentTypeKey]).contentType)
            ?? UTType(filenameExtension: ext)

        if let contentType {
            if contentType.conforms(to: .movie) || contentType.conforms(to: .video) {
                return .video
            }
            if contentType.conforms(to: .image) || contentType.conforms(to: .rawImage) {
                return .image
            }
        }

        if Self.knownVideoExtensions.contains(ext) {
            return .video
        }
        if Self.knownImageExtensions.contains(ext) {
            return .image
        }

        return .other
    }

    // MARK: - Image / HEIC / RAW Metadata (ImageIO)

    /// Reads EXIF/TIFF/IPTC/PNG capture dates directly from file headers without decoding pixel data.
    /// Supports JPEG, TIFF, PNG, HEIC/HEIF, and Apple Camera RAW formats (DNG, CR2, CR3, NEF, ARW, etc.).
    public func extractImageDate(from url: URL) -> Date? {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, options) as? [CFString: Any] else {
            return nil
        }

        let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any]
        let iptc = properties[kCGImagePropertyIPTCDictionary] as? [CFString: Any]
        let png = properties[kCGImagePropertyPNGDictionary] as? [CFString: Any]

        // 1. EXIF DateTimeOriginal (preferred camera shutter date)
        if let rawDate = exif?[kCGImagePropertyExifDateTimeOriginal] as? String {
            let offset = exif?[kCGImagePropertyExifOffsetTimeOriginal] as? String
            if let parsed = parseExifDateString(rawDate, offsetString: offset) {
                return parsed
            }
        }

        // 2. EXIF DateTimeDigitized
        if let rawDate = exif?[kCGImagePropertyExifDateTimeDigitized] as? String {
            let offset = exif?[kCGImagePropertyExifOffsetTimeDigitized] as? String
            if let parsed = parseExifDateString(rawDate, offsetString: offset) {
                return parsed
            }
        }

        // 3. TIFF DateTime
        if let rawDate = tiff?[kCGImagePropertyTIFFDateTime] as? String {
            let offset = exif?[kCGImagePropertyExifOffsetTime] as? String
            if let parsed = parseExifDateString(rawDate, offsetString: offset) {
                return parsed
            }
        }

        // 4. IPTC DateCreated (+ optional TimeCreated)
        if let iptcDate = iptc?[kCGImagePropertyIPTCDateCreated] as? String {
            let iptcTime = iptc?[kCGImagePropertyIPTCTimeCreated] as? String
            if let parsed = parseIPTCDate(dateString: iptcDate, timeString: iptcTime) {
                return parsed
            }
        }

        // 5. PNG Creation Time
        if let pngCreationTime = png?[kCGImagePropertyPNGCreationTime] as? String {
            if let parsed = parseExifDateString(pngCreationTime, offsetString: nil) {
                return parsed
            }
        }

        return nil
    }

    // MARK: - Video Metadata (AVFoundation)

    /// Reads embedded creation date metadata from video containers (QuickTime `.mov`, MPEG-4 `.mp4`, etc.).
    public func extractVideoDate(from url: URL) async -> Date? {
        let asset = AVURLAsset(url: url)

        // 1. Standard AVAsset creationDate property
        if let creationItem = try? await asset.load(.creationDate),
           let date = await parseMetadataItemDate(creationItem),
           isValidVideoDate(date) {
            return date
        }

        // 2. Fallback across common QuickTime / ISO metadata identifiers
        if let metadataItems = try? await asset.load(.metadata) {
            let preferredIdentifiers: [AVMetadataIdentifier] = [
                .quickTimeMetadataCreationDate,
                .quickTimeUserDataCreationDate,
                .commonIdentifierCreationDate,
                .isoUserDataDate
            ]

            for identifier in preferredIdentifiers {
                let matching = AVMetadataItem.metadataItems(from: metadataItems, filteredByIdentifier: identifier)
                for item in matching {
                    if let date = await parseMetadataItemDate(item), isValidVideoDate(date) {
                        return date
                    }
                }
            }
        }

        return nil
    }

    private func parseMetadataItemDate(_ item: AVMetadataItem) async -> Date? {
        if let dateValue = try? await item.load(.dateValue) {
            return dateValue
        }
        if let stringValue = try? await item.load(.stringValue) {
            if let isoDate = parseISO8601Date(stringValue) {
                return isoDate
            }
            if let exifStyleDate = parseExifDateString(stringValue, offsetString: nil) {
                return exifStyleDate
            }
        }
        return nil
    }

    /// Rejects QuickTime/MP4 zero-epoch sentinel dates (`1904-01-01T00:00:00Z`).
    private func isValidVideoDate(_ date: Date) -> Bool {
        abs(date.timeIntervalSince(Self.quickTimeZeroEpoch)) > 86_400
    }

    // MARK: - Filesystem Modification Date Fallback

    private func readFileModificationDate(for url: URL) throws -> Date {
        do {
            let values = try url.resourceValues(forKeys: [.contentModificationDateKey, .creationDateKey])
            if let modificationDate = values.contentModificationDate {
                return modificationDate
            }
            if let creationDate = values.creationDate {
                return creationDate
            }
            throw ExtractionError.unreadableFile(url, "File has no modification or creation date.")
        } catch let error as ExtractionError {
            throw error
        } catch {
            throw ExtractionError.unreadableFile(url, error.localizedDescription)
        }
    }

    // MARK: - Date String Parsers

    func parseExifDateString(_ raw: String, offsetString: String?) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("0000:00:00"),
              !trimmed.hasPrefix("0000-00-00") else {
            return nil
        }

        // If the string itself is already ISO-8601 (with timezone or T separator), try ISO parsing first.
        if trimmed.contains("T"), let isoDate = parseISO8601Date(trimmed) {
            return isoDate
        }

        let resolvedTimeZone = offsetString.flatMap(parseTimeZoneOffset) ?? defaultTimeZone
        let formats = [
            "yyyy:MM:dd HH:mm:ssXXXXX",
            "yyyy:MM:dd HH:mm:ss",
            "yyyy-MM-dd HH:mm:ssXXXXX",
            "yyyy-MM-dd HH:mm:ss",
            "yyyy:MM:dd"
        ]

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = resolvedTimeZone

        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }

        return nil
    }

    private func parseIPTCDate(dateString: String, timeString: String?) -> Date? {
        let cleanedDate = dateString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanedDate.count == 8 else { return nil }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = defaultTimeZone

        if let timeString = timeString?.trimmingCharacters(in: .whitespacesAndNewlines), !timeString.isEmpty {
            let combined = "\(cleanedDate) \(timeString)"
            for format in ["yyyyMMdd HHmmssZZZZZ", "yyyyMMdd HHmmssZZZ", "yyyyMMdd HHmmss"] {
                formatter.dateFormat = format
                if let date = formatter.date(from: combined) {
                    return date
                }
            }
        }

        formatter.dateFormat = "yyyyMMdd"
        return formatter.date(from: cleanedDate)
    }

    private func parseISO8601Date(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let withFractional = ISO8601DateFormatter()
        withFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFractional.date(from: trimmed) {
            return date
        }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        return standard.date(from: trimmed)
    }

    private func parseTimeZoneOffset(_ offset: String) -> TimeZone? {
        let trimmed = offset.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "Z" || trimmed == "z" {
            return TimeZone(secondsFromGMT: 0)
        }

        let normalized = trimmed.replacingOccurrences(of: ":", with: "")
        guard normalized.count == 5,
              let signChar = normalized.first,
              signChar == "+" || signChar == "-",
              let hours = Int(normalized.dropFirst().prefix(2)),
              let minutes = Int(normalized.suffix(2)) else {
            return nil
        }

        let sign = (signChar == "+") ? 1 : -1
        let seconds = sign * ((hours * 3600) + (minutes * 60))
        return TimeZone(secondsFromGMT: seconds)
    }
}
