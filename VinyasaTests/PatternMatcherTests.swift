import Foundation
import Testing
@testable import VinyasaEngine

struct PatternMatcherTests {
    @Test func wildcardExamplesFromVinyasaManual() throws {
        // *.jpg matches at least one char before .jpg, case-insensitively
        let jpg = try CompiledPattern(pattern: "*.jpg")
        #expect(!jpg.isRegularExpression)
        #expect(jpg.matches("violin.jpg"))
        #expect(jpg.matches("viola.jpg"))
        #expect(jpg.matches("cello.jPg"))
        #expect(!jpg.matches("jpg.txt"))
        #expect(!jpg.matches("violin.jpg.backup"))
        #expect(!jpg.matches("violinjpg"))
        #expect(!jpg.matches(".jpg"))

        // *.mov
        let mov = try CompiledPattern(pattern: "*.mov")
        #expect(mov.matches("picnic.mov"))
        #expect(mov.matches("DogCow.MOV"))
        #expect(!mov.matches("dogcow.mov copy 2"))

        // Exact literal match (case-insensitive)
        let index = try CompiledPattern(pattern: "index.txt")
        #expect(index.matches("index.txt"))
        #expect(index.matches("Index.TXT"))
        #expect(index.matches("iNdEx.TxT"))
        #expect(!index.matches("other_index.txt"))

        // ?p* requires 1 char + 'p' + at least 1 char
        let questionStar = try CompiledPattern(pattern: "?p*")
        #expect(questionStar.matches("2P200"))
        #expect(!questionStar.matches("P200"))
        #expect(!questionStar.matches("22P200"))
        #expect(!questionStar.matches("2P"))
    }

    @Test func wildcardEscapesRegexMetacharacters() throws {
        let pattern = try CompiledPattern(pattern: "photo (1)+[a].jpg")
        #expect(pattern.matches("photo (1)+[a].jpg"))
        #expect(!pattern.matches("photo 1a.jpg"))
    }

    @Test func anchoredCaseInsensitiveRegexPatterns() throws {
        let panorama = try CompiledPattern(pattern: #"/panorama\d+/"#)
        #expect(panorama.isRegularExpression)
        #expect(panorama.matches("Panorama01"))
        #expect(panorama.matches("panorama123"))
        #expect(!panorama.matches("my_panorama01"))
        #expect(!panorama.matches("panorama01_extra"))
        #expect(!panorama.matches("panorama"))

        // Alternation stays fully anchored
        let media = try CompiledPattern(pattern: #"/.*\.(heic|dng|cr3)/"#)
        #expect(media.matches("IMG_1000.HEIC"))
        #expect(media.matches("RAW_001.dng"))
        #expect(!media.matches("RAW_001.dng.xmp"))
    }

    @Test func trailingModifiersAfterSlashFallBackToWildcard() throws {
        // Per Vinyasa manual: modifiers after closing slash are unsupported and treated as wildcard.
        let pattern = try CompiledPattern(pattern: "/foo/i")
        #expect(!pattern.isRegularExpression)
        #expect(!pattern.matches("foo"))
        #expect(pattern.matches("/foo/i"))
    }

    @Test func invalidRegexIsReportedGracefully() {
        #expect(throws: PatternSyntaxError.self) {
            _ = try CompiledPattern(pattern: "/[unclosed/")
        }

        let set = PatternSet(patterns: ["*.jpg", "/[unclosed/", "*.heic"])
        #expect(set.compiledPatterns.count == 2)
        #expect(set.invalidPatterns.count == 1)
        #expect(set.invalidPatterns[0].rawPattern == "/[unclosed/")
        #expect(set.matchesAny("test.heic"))
    }
}
