import Domain
import SwiftUI

public struct ConnectionsView: View {
    private let model: ConnectionsViewModel
    private let gymPicker: () -> AnyView
    @Environment(\.dismiss) private var dismiss
    @State private var pickingGym = false

    /// - Parameter gymPicker: builds the "choose your gym" screen (CoreLocation/MapKit live in the app target).
    public init(model: ConnectionsViewModel, gymPicker: @escaping () -> AnyView) {
        self.model = model
        self.gymPicker = gymPicker
    }

    public var body: some View {
        NavigationStack {
            List {
                // First, so it is on screen whichever row it came from.
                if let message = model.errorMessage, !message.isEmpty {
                    Section { Label(message, systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red).accessibilityIdentifier("connections-error") }
                }
                gymSection
                musicSection
                stravaSection
            }
            .navigationTitle(String(localized: "Connections"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(String(localized: "Done")) { dismiss() } } }
            .task { await model.run() }
            .sheet(isPresented: $pickingGym, onDismiss: { Task { await model.refresh() } }) { gymPicker() }
        }
    }

    private var gymSection: some View {
        Section {
            Button {
                pickingGym = true
            } label: {
                HStack {
                    Text(String(localized: "My gym"))
                    Spacer()
                    Text(verbatim: model.status.gymName ?? String(localized: "Choose")).foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(.primary)
            .accessibilityIdentifier("choose-gym")
            Toggle(isOn: Binding(get: { model.status.gymDetectionOn }, set: { on in Task { await model.setGymDetection(on) } })) {
                Text(String(localized: "Start workouts automatically"))
            }
            .disabled(model.busy == .gym || model.status.gymName == nil)
            .accessibilityIdentifier("toggle-gym-detection")
        } header: { Text(String(localized: "Gym")) } footer: {
            Text(String(localized: "When you stay at your gym for 30 minutes, today's workout starts on its own. Your location stays on this phone."))
        }
    }

    @ViewBuilder private var musicSection: some View {
        Section {
            if model.status.spotifyAvailable {
                service("Spotify", icon: "headphones", state: model.status.spotifyConnected ? String(localized: "Connected") : nil, busy: model.busy == .spotify) {
                    if model.status.spotifyConnected {
                        Button(String(localized: "Disconnect"), role: .destructive) { Task { await model.disconnectSpotify() } }
                            .accessibilityLabel(String(localized: "Disconnect Spotify"))
                            .accessibilityIdentifier("disconnect-spotify")
                    } else {
                        Button(String(localized: "Connect")) { Task { await model.connectSpotify() } }
                            .accessibilityLabel(String(localized: "Connect Spotify"))
                            .accessibilityIdentifier("connect-spotify")
                    }
                }
            } else {
                unavailable("Spotify", icon: "headphones")
            }

            if model.status.lastfmAvailable {
                if let user = model.status.lastfmUser {
                    service("Last.fm", icon: "waveform", state: user, busy: model.busy == .lastfm) {
                        Button(String(localized: "Disconnect"), role: .destructive) { Task { await model.disconnectLastFM() } }
                            .accessibilityLabel(String(localized: "Disconnect Last.fm"))
                            .accessibilityIdentifier("disconnect-lastfm")
                    }
                } else {
                    lastfmForm
                }
            } else {
                unavailable("Last.fm", icon: "waveform")
            }

            if model.status.isMusicConnected {
                Button { Task { await model.checkMusic() } } label: {
                    HStack {
                        Label(String(localized: "Test the connection"), systemImage: "arrow.clockwise.circle")
                        Spacer()
                        if model.busy == .musicCheck { ProgressView() }
                    }
                }
                .disabled(model.busy != nil)
                .accessibilityIdentifier("check-music")
                if let check = model.musicCheck {
                    Label(check.message(), systemImage: check.isWorking ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(check.isWorking ? Theme.accent : Color.red)
                        .accessibilityIdentifier("music-check-result")
                }
                Toggle(String(localized: "Show songs in my posts"),
                       isOn: Binding(get: { model.preferences.includeMusicInPosts }, set: { on in Task { await model.setIncludeMusic(on) } }))
                    .accessibilityIdentifier("toggle-music-in-posts")
            }
        } header: { Text(String(localized: "Automatic songs")) } footer: {
            Text(String(localized: "Connecting puts the songs you trained to on your cards. We only read song names, artists and when they played."))
        }

        Section {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Spotify · Deezer · YouTube Music").font(.subheadline.weight(.semibold))
                    Text(String(localized: "In the feed, tap the note on a card and paste the song's link. No account needed.")).font(.footnote).foregroundStyle(.secondary)
                }
            } icon: { Image(systemName: "link").foregroundStyle(Theme.accent) }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("songs-by-link")
        } header: { Text(String(localized: "Songs by link")) } footer: {
            Text(String(localized: "Deezer and YouTube Music don't offer apps your listening history. If your player reports to Last.fm, connect it above and those songs come in on their own."))
        }
    }

    private var lastfmForm: some View {
        @Bindable var model = model
        return VStack(alignment: .leading, spacing: 8) {
            Label { Text(verbatim: "Last.fm") } icon: { Image(systemName: "waveform").foregroundStyle(Theme.accent) }
            HStack {
                TextField(String(localized: "Last.fm user name"), text: $model.lastfmUserText)
                    .autocorrectionDisabled()
                    #if os(iOS)
                    .textInputAutocapitalization(.never)
                    #endif
                    .submitLabel(.go)
                    .onSubmit { Task { await model.connectLastFM() } }
                    .accessibilityIdentifier("lastfm-user")
                if model.busy == .lastfm { ProgressView() } else {
                    Button(String(localized: "Connect")) { Task { await model.connectLastFM() } }
                        .buttonStyle(.borderless)
                        .disabled(model.lastfmUserText.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityLabel(String(localized: "Connect Last.fm"))
                        .accessibilityIdentifier("connect-lastfm")
                }
            }
        }
    }

    private func service<Action: View>(_ name: String, icon: String, state: String?, busy: Bool, @ViewBuilder action: () -> Action) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(Theme.accent).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name)
                if let state { Text(verbatim: state).font(.footnote).foregroundStyle(.secondary) }
            }
            Spacer()
            if busy { ProgressView() } else { action().buttonStyle(.borderless).frame(minHeight: 44) }
        }
    }

    private func unavailable(_ name: String, icon: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(.secondary).frame(width: 24).accessibilityHidden(true)
            Text(verbatim: name)
            Spacer()
            Text(String(localized: "Not set up in this build")).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var stravaSection: some View {
        Section {
            if model.status.stravaAvailable {
                if model.stravaConnected {
                    Toggle(String(localized: "Share with my trainer"),
                           isOn: Binding(get: { model.preferences.shareStravaWithTrainer }, set: { on in Task { await model.setShareStravaWithTrainer(on) } }))
                        .accessibilityIdentifier("toggle-share-strava")
                    Button(String(localized: "Disconnect Strava"), role: .destructive) { Task { await model.disconnectStrava() } }
                } else {
                    Button(String(localized: "Connect Strava")) { Task { await model.connectStrava() } }
                        .disabled(model.busy == .strava)
                        .accessibilityIdentifier("connect-strava")
                }
            } else {
                Text(String(localized: "Not set up in this build")).foregroundStyle(.secondary)
            }
        } header: { Text("Strava") } footer: {
            Text(String(localized: "Activities you finish on Strava appear in your feed. Disconnecting deletes the copies we stored."))
        }
    }
}
