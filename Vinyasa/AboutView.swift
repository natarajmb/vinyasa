#if os(macOS)
import AppKit
import Foundation
import SwiftUI

/// Custom macOS About window displaying Vinyasa's icon, English and Sanskrit names,
/// version information, license link, and copyright notice.
struct AboutView: View {
    private var shortVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    private var buildIdentifier: String {
        if let gitCommit = Bundle.main.object(forInfoDictionaryKey: "VinyasaGitCommit") as? String,
           !gitCommit.isEmpty {
            return gitCommit
        }
        return Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    }

    private var copyright: String? {
        Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
    }

    private var licenseText: AttributedString {
        var result = AttributedString(String(localized: .aboutLicensePrefix))
        var link = AttributedString(String(localized: .aboutLicenseName))
        link.link = VinyasaConstants.ExternalURL.apacheLicense
        result.append(link)
        result.append(AttributedString(String(localized: .aboutLicenseSuffix)))
        return result
    }

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 80, height: 80)

            VStack(spacing: 2) {
                Text(.appName)
                    .font(.title2.bold())

                Text(.aboutSanskritName)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }

            if !shortVersion.isEmpty {
                Text(.aboutVersion(version: shortVersion, build: buildIdentifier))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Text(licenseText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 4)

            if let copyright, !copyright.isEmpty {
                Text(verbatim: copyright)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 8)
        .padding(.bottom, 22)
        .frame(width: 300)
        .background {
            Color.clear
                .contentShape(Rectangle())
                .gesture(WindowDragGesture())
        }
    }
}

#Preview {
    AboutView()
}
#endif
