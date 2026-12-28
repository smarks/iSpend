//
//  AboutView.swift
//  iSpend
//
//  Created by Spencer Marks on 8/27/24.
//

import Foundation
import SwiftUI

/// Values the app reads from its Info.plist.
///
/// The privacy policy URL lives only in Info.plist under `privacyPolicyURLKey`;
/// the App Store listing reads the same key, so the two cannot drift apart.
enum AppInfo {
    static let privacyPolicyURLKey = "ISpendPrivacyPolicyURL"

    enum Error: Swift.Error, Equatable {
        case missingKey(String)
        case notHTTPSURL(String)
    }

    /// Reads the privacy policy URL from `bundle`, throwing if the key is
    /// missing or its value is not an https URL.
    static func privacyPolicyURL(in bundle: Bundle) throws -> URL {
        try privacyPolicyURL(fromInfoValue: bundle.object(forInfoDictionaryKey: privacyPolicyURLKey))
    }

    /// Validates the raw Info.plist value for `privacyPolicyURLKey`.
    static func privacyPolicyURL(fromInfoValue infoValue: Any?) throws -> URL {
        guard let value = infoValue as? String else {
            throw Error.missingKey(privacyPolicyURLKey)
        }
        guard let url = URL(string: value), url.scheme == "https", url.host() != nil else {
            throw Error.notHTTPSURL(value)
        }
        return url
    }

    /// The app's privacy policy URL. A missing or malformed key is a build
    /// defect, so it stops the app rather than showing a dead link.
    static var privacyPolicyURL: URL {
        do {
            return try privacyPolicyURL(in: .main)
        } catch {
            fatalError("Info.plist privacy policy URL is unusable: \(error)")
        }
    }
}

struct AboutView: View {
    let version: String
    let buildNumber: String
    let appIcon: UIImage?

    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            // Scrolls only when the text is too large for the screen.
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
            .navigationTitle("About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }

    private var content: some View {
        VStack(spacing: 10) {
            appTitle
            appIconImage
            appDescription
            versionInformation
            developerInformation
            linksSection
        }
        .multilineTextAlignment(.center)
        .padding()
        .frame(maxWidth: .infinity)
    }

    private var appTitle: some View {
        Text(verbatim: "iSpend")
            .bold()
            .font(.headline)
    }

    private var appIconImage: some View {
        Group {
            if let appIcon {
                Image(uiImage: appIcon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 100, height: 100)
            } else {
                Image(systemName: "app.fill")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 100, height: 100)
            }
        }
    }

    private var appDescription: some View {
        Text("Thoughtful spending made easier")
            .italic()
            .font(.caption)
    }

    private var versionInformation: some View {
        VStack {
            Text("Version \(version)")
                .font(.footnote)
            Text("(build \(buildNumber))")
                .font(.caption)
        }
    }

    private var developerInformation: some View {
        VStack {
            Text("Designed & Programmed by:")
                .font(.caption)
            Text(verbatim: "Spencer Marks ⌭ Origami Software")
                .font(.caption)
        }
    }

    private var linksSection: some View {
        VStack {
            Link("Origami Software", destination: URL(string: "https://origamisoftware.com")!)
            Link("M.I.T. licensed Source Code", destination: URL(string: "https://github.com/smarks/iSpend")!)
            Link("Privacy Policy", destination: AppInfo.privacyPolicyURL)
            Link("Thanks Paul", destination: URL(string: "https://www.hackingwithswift.com")!)
        }
        .font(.caption)
    }
}
