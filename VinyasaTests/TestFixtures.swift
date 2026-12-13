import AVFoundation
import CoreGraphics
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Shared temporary file & media fixture builders for Vinyasa unit tests.
nonisolated enum TestFixtures {
    static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    static func makeUTCDate(
        year: Int,
        month: Int,
        day: Int,
        hour: Int = 12,
        minute: Int = 0,
        second: Int = 0
    ) -> Date {
        let components = DateComponents(
            calendar: utcCalendar,
            timeZone: TimeZone(secondsFromGMT: 0),
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute,
            second: second
        )
        return components.date!
    }

    static func makeTempDirectory(prefix: String = "VinyasaTests") throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func setModificationDate(_ date: Date, at url: URL) throws {
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: url.path)
    }

    /// Creates a real 16x16 image file (JPEG, HEIC, TIFF, etc.) with optional EXIF capture date metadata.
    static func writeImage(
        to url: URL,
        type: UTType,
        exifDateOriginal: String? = nil,
        exifOffsetOriginal: String? = nil,
        modificationDate: Date? = nil,
        pixelRGB: (CGFloat, CGFloat, CGFloat) = (0.8, 0.4, 0.2)
    ) throws {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

        guard let context = CGContext(
            data: nil,
            width: 16,
            height: 16,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else {
            throw FixtureError.failedToCreateImage
        }

        context.setFillColor(red: pixelRGB.0, green: pixelRGB.1, blue: pixelRGB.2, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: 16, height: 16))

        guard let cgImage = context.makeImage() else {
            throw FixtureError.failedToCreateImage
        }

        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            type.identifier as CFString,
            1,
            nil
        ) else {
            throw FixtureError.failedToCreateDestination(type.identifier)
        }

        var properties: [CFString: Any] = [:]
        if let exifDateOriginal {
            var exif: [CFString: Any] = [
                kCGImagePropertyExifDateTimeOriginal: exifDateOriginal
            ]
            if let exifOffsetOriginal {
                exif[kCGImagePropertyExifOffsetTimeOriginal] = exifOffsetOriginal
            }
            properties[kCGImagePropertyExifDictionary] = exif
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw FixtureError.failedToFinalizeImage(url)
        }

        if let modificationDate {
            try setModificationDate(modificationDate, at: url)
        }
    }

    /// Creates a minimal real QuickTime `.mov` video with an embedded creation date metadata atom.
    static func writeVideo(
        to url: URL,
        creationDate: Date?,
        modificationDate: Date? = nil
    ) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)

        if let creationDate {
            let metadataItem = AVMutableMetadataItem()
            metadataItem.identifier = .quickTimeMetadataCreationDate
            metadataItem.keySpace = .quickTimeMetadata
            metadataItem.value = ISO8601DateFormatter().string(from: creationDate) as NSString
            metadataItem.dataType = kCMMetadataBaseDataType_UTF8 as String
            writer.metadata = [metadataItem]
        }

        let width = 64
        let height = 64
        let videoSettings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        let receiver = writer.inputPixelBufferReceiver(
            for: input,
            pixelBufferAttributes: nil
        )

        try writer.start()
        writer.startSession(atSourceTime: .zero)

        var rawBuffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            kCVPixelFormatType_32BGRA,
            nil,
            &rawBuffer
        )
        guard status == kCVReturnSuccess, let buffer = rawBuffer else {
            throw FixtureError.failedToCreateVideo
        }

        let readOnlyBuffer = CVReadOnlyPixelBuffer(unsafeBuffer: buffer)
        try await receiver.append(readOnlyBuffer, with: .zero)
        receiver.finish()
        await writer.finishWriting()

        if writer.status == .failed {
            throw writer.error ?? FixtureError.failedToCreateVideo
        }

        if let modificationDate {
            try setModificationDate(modificationDate, at: url)
        }
    }

    enum FixtureError: Error {
        case failedToCreateImage
        case failedToCreateDestination(String)
        case failedToFinalizeImage(URL)
        case failedToCreateVideo
    }
}
