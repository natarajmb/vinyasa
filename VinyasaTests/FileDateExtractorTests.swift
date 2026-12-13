import Foundation
import Testing
import UniformTypeIdentifiers
@testable import VinyasaEngine

struct FileDateExtractorTests {
    private let utc = TimeZone(secondsFromGMT: 0)!

    @Test func extractsExifDateFromJPEGWithOffset() async throws {
        let tempDir = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let jpegURL = tempDir.appendingPathComponent("camera.jpg")
        let fallbackModDate = TestFixtures.makeUTCDate(year: 2025, month: 1, day: 1)

        try TestFixtures.writeImage(
            to: jpegURL,
            type: .jpeg,
            exifDateOriginal: "2021:07:04 18:30:00",
            exifOffsetOriginal: "+02:00",
            modificationDate: fallbackModDate
        )

        let extractor = FileDateExtractor(defaultTimeZone: utc)
        let extracted = try await extractor.extractDate(for: jpegURL)

        #expect(extracted.source == .exifImageMetadata)
        // 18:30:00+02:00 == 16:30:00Z
        let expected = TestFixtures.makeUTCDate(year: 2021, month: 7, day: 4, hour: 16, minute: 30, second: 0)
        #expect(abs(extracted.date.timeIntervalSince(expected)) < 1)
    }

    @Test func extractsExifDateFromHEIC() async throws {
        let tempDir = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let heicURL = tempDir.appendingPathComponent("iphone_photo.heic")
        let fallbackModDate = TestFixtures.makeUTCDate(year: 2026, month: 6, day: 15)

        try TestFixtures.writeImage(
            to: heicURL,
            type: .heic,
            exifDateOriginal: "2023:11:28 09:15:42",
            modificationDate: fallbackModDate
        )

        let extractor = FileDateExtractor(defaultTimeZone: utc)
        let extracted = try await extractor.extractDate(for: heicURL)

        #expect(extracted.source == .exifImageMetadata)
        let expected = TestFixtures.makeUTCDate(year: 2023, month: 11, day: 28, hour: 9, minute: 15, second: 42)
        #expect(abs(extracted.date.timeIntervalSince(expected)) < 1)
    }

    @Test func extractsExifDateFromDNGStyleRAWContainer() async throws {
        let tempDir = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // DNG files are TIFF-based containers; ImageIO reads their EXIF header identically.
        let rawURL = tempDir.appendingPathComponent("capture.dng")
        let fallbackModDate = TestFixtures.makeUTCDate(year: 2026, month: 2, day: 2)

        try TestFixtures.writeImage(
            to: rawURL,
            type: .tiff,
            exifDateOriginal: "2019:05:12 14:05:00",
            modificationDate: fallbackModDate
        )

        let extractor = FileDateExtractor(defaultTimeZone: utc)
        let extracted = try await extractor.extractDate(for: rawURL)

        #expect(extracted.source == .exifImageMetadata)
        let expected = TestFixtures.makeUTCDate(year: 2019, month: 5, day: 12, hour: 14, minute: 5, second: 0)
        #expect(abs(extracted.date.timeIntervalSince(expected)) < 1)
    }

    @Test func extractsCreationDateFromVideoMetadata() async throws {
        let tempDir = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let videoURL = tempDir.appendingPathComponent("clip.mov")
        let embeddedDate = TestFixtures.makeUTCDate(year: 2022, month: 8, day: 21, hour: 15, minute: 45, second: 0)
        let fallbackModDate = TestFixtures.makeUTCDate(year: 2026, month: 1, day: 10)

        try await TestFixtures.writeVideo(
            to: videoURL,
            creationDate: embeddedDate,
            modificationDate: fallbackModDate
        )

        let extractor = FileDateExtractor(defaultTimeZone: utc)
        let extracted = try await extractor.extractDate(for: videoURL)

        #expect(extracted.source == .videoMetadata)
        #expect(abs(extracted.date.timeIntervalSince(embeddedDate)) < 2)
    }

    @Test func ignoresZeroedExifAndFallsBackToModificationDate() async throws {
        let tempDir = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let jpegURL = tempDir.appendingPathComponent("bad_exif.jpg")
        let fallbackModDate = TestFixtures.makeUTCDate(year: 2020, month: 3, day: 14, hour: 10, minute: 0, second: 0)

        try TestFixtures.writeImage(
            to: jpegURL,
            type: .jpeg,
            exifDateOriginal: "0000:00:00 00:00:00",
            modificationDate: fallbackModDate
        )

        let extractor = FileDateExtractor(defaultTimeZone: utc)
        let extracted = try await extractor.extractDate(for: jpegURL)

        #expect(extracted.source == .fileModificationDate)
        #expect(abs(extracted.date.timeIntervalSince(fallbackModDate)) < 2)
    }

    @Test func respectsUseEmbeddedMediaDatesFlag() async throws {
        let tempDir = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let jpegURL = tempDir.appendingPathComponent("photo.jpg")
        let modDate = TestFixtures.makeUTCDate(year: 2024, month: 9, day: 9)

        try TestFixtures.writeImage(
            to: jpegURL,
            type: .jpeg,
            exifDateOriginal: "2018:01:01 12:00:00",
            modificationDate: modDate
        )

        let extractor = FileDateExtractor(defaultTimeZone: utc)
        let extracted = try await extractor.extractDate(for: jpegURL, useEmbeddedMediaDates: false)

        #expect(extracted.source == .fileModificationDate)
        #expect(abs(extracted.date.timeIntervalSince(modDate)) < 2)
    }

    @Test func genericTextFileUsesModificationDate() async throws {
        let tempDir = try TestFixtures.makeTempDirectory()
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let noteURL = tempDir.appendingPathComponent("notes.txt")
        let modDate = TestFixtures.makeUTCDate(year: 2017, month: 12, day: 31)
        try Data("hello".utf8).write(to: noteURL)
        try TestFixtures.setModificationDate(modDate, at: noteURL)

        let extractor = FileDateExtractor(defaultTimeZone: utc)
        let extracted = try await extractor.extractDate(for: noteURL)

        #expect(extracted.source == .fileModificationDate)
        #expect(abs(extracted.date.timeIntervalSince(modDate)) < 2)
    }
}
