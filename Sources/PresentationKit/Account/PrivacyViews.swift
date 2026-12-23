import Domain
import Observation
import SwiftUI

/// The health-data notice at first access: what is asked, why, who sees it, how to undo it — and one switch that starts off (LGPD art. 8 and 11).
struct HealthDataNotice: View {
    @Binding var accepted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(String(localized: "Your health data"), systemImage: "heart.text.square").font(.headline)
            Text(String(localized: "To plan and follow your training, FitCoach stores your workouts, height, weight, age and the measurements your trainer takes. Only you and your trainer can see them."))
                .font(.subheadline).foregroundStyle(.secondary)
            Text(String(localized: "You can download everything or delete your account at any time in Settings → Privacy and my data."))
                .font(.subheadline).foregroundStyle(.secondary)
            Toggle(String(localized: "I agree to the use of my health data for my training"), isOn: $accepted)
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("first-access-consent")
        }
        .card()
    }
}

/// The student's own controls over their data: take a copy, or erase everything.
@MainActor
@Observable
public final class PrivacyViewModel {
    public var password = ""
    public var isConfirmingDeletion = false
    public private(set) var exportFile: URL?
    public private(set) var isExporting = false
    public private(set) var isDeleting = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let export: () async throws -> URL
    @ObservationIgnored private let delete: (String) async throws -> Void

    /// - Parameters:
    ///   - export: writes the copy to a temporary file and returns where it is.
    ///   - delete: confirms the password, erases the account on the server and this device, and signs out.
    public init(export: @escaping () async throws -> URL, delete: @escaping (String) async throws -> Void) {
        self.export = export
        self.delete = delete
    }

    public func makeExport() async {
        isExporting = true
        errorMessage = nil
        defer { isExporting = false }
        do { exportFile = try await export() } catch { errorMessage = String(localized: "Couldn't prepare your data. Please try again.") }
    }

    public var canDelete: Bool { !password.isEmpty && !isDeleting }

    public func deleteAccount() async {
        guard canDelete else { return }
        isDeleting = true
        errorMessage = nil
        defer { isDeleting = false; password = "" }
        do { try await delete(password) } catch { errorMessage = Self.message(for: error) }
    }

    static func message(for error: Error) -> String {
        switch error as? AccountDeletionError {
        case .wrongPassword: return String(localized: "That password isn't right.")
        case .offline: return String(localized: "No connection. Try again.")
        case .notConfigured: return String(localized: "Deleting accounts isn't set up in this build.")
        case .failed, nil: return String(localized: "Couldn't delete everything. Please try again.")
        }
    }
}

public struct PrivacyView: View {
    @Bindable private var model: PrivacyViewModel

    public init(model: PrivacyViewModel) { self.model = model }

    public var body: some View {
        List {
            if let message = model.errorMessage {
                Section { Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).accessibilityIdentifier("privacy-error") }
            }
            Section {
                fact("figure.strengthtraining.traditional", String(localized: "Workouts and body measurements"), String(localized: "You and your trainer"))
                fact("photo", String(localized: "Photos on cards"), String(localized: "You and your trainer"))
                fact("rectangle.stack", String(localized: "Cards and songs"), String(localized: "Only you, until you share them"))
                fact("location", String(localized: "Your gym's location"), String(localized: "Stays on this phone"))
            } header: { Text(String(localized: "Who sees what")) }

            Section {
                if let file = model.exportFile {
                    ShareLink(item: file) { Label(String(localized: "Save or send my data"), systemImage: "square.and.arrow.up") }
                        .accessibilityIdentifier("share-export")
                } else {
                    Button { Task { await model.makeExport() } } label: {
                        HStack {
                            Label(String(localized: "Prepare a copy of my data"), systemImage: "arrow.down.doc")
                            Spacer()
                            if model.isExporting { ProgressView() }
                        }
                    }
                    .disabled(model.isExporting)
                    .accessibilityIdentifier("make-export")
                }
            } footer: { Text(String(localized: "A JSON file with your workouts, plans, measurements, check-ins, cards and songs.")) }

            Section {
                SecureField(String(localized: "Your password"), text: $model.password).accessibilityIdentifier("delete-password")
                Button(role: .destructive) { model.isConfirmingDeletion = true } label: {
                    HStack { Text(String(localized: "Delete my account")); Spacer(); if model.isDeleting { ProgressView() } }
                }
                .disabled(!model.canDelete)
                .accessibilityIdentifier("delete-account")
            } header: { Text(String(localized: "Delete account")) } footer: {
                Text(String(localized: "Erases your workouts, measurements, photos, cards and login for good. Your trainer loses access to them too. This can't be undone."))
            }
        }
        .navigationTitle(String(localized: "Privacy and my data"))
        .confirmationDialog(String(localized: "Delete your account and all your data?"), isPresented: $model.isConfirmingDeletion, titleVisibility: .visible) {
            Button(String(localized: "Delete everything"), role: .destructive) { Task { await model.deleteAccount() } }
            Button(String(localized: "Keep my account"), role: .cancel) {}
        }
    }

    private func fact(_ icon: String, _ what: String, _ who: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: what)
                Text(verbatim: who).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
