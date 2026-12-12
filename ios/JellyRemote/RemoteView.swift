import SwiftUI

struct RemoteView: View {
    @Environment(AppState.self) private var state
    @State private var dragPosition: Double?
    @State private var dragVolume: Double?

    var body: some View {
        NavigationStack {
            Group {
                if let session = state.current, let item = session.nowPlayingItem {
                    player(session, item)
                } else {
                    ContentUnavailableView(
                        state.current == nil ? "Aucun appareil" : "Aucune lecture en cours",
                        systemImage: "play.slash",
                        description: Text(state.error ?? "Lance une lecture dans Jellyfin sur ton PC.")
                    )
                }
            }
            .navigationTitle(state.current?.deviceName ?? "JellyRemote")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        ForEach(state.sessions) { s in
                            Button {
                                state.select(s.id)
                            } label: {
                                if s.id == state.current?.id { Label(s.label, systemImage: "checkmark") }
                                else { Text(s.label) }
                            }
                        }
                    } label: {
                        Image(systemName: "tv")
                    }
                    .disabled(state.sessions.isEmpty)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Déconnexion", systemImage: "rectangle.portrait.and.arrow.right") { state.logout() }
                }
            }
        }
        .task {
            while !Task.isCancelled {
                await state.refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func player(_ session: Session, _ item: Item) -> some View {
        let paused = session.playState?.isPaused == true
        let muted = session.playState?.isMuted == true

        return VStack(spacing: 20) {
            AsyncImage(url: state.client?.imageURL(for: item)) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                RoundedRectangle(cornerRadius: 16).fill(.quaternary)
                    .overlay(Image(systemName: "film").font(.largeTitle).foregroundStyle(.secondary))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 4) {
                Text(item.name ?? "").font(.title3.bold()).lineLimit(1)
                Text(item.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }

            TimelineView(.periodic(from: .now, by: 0.5)) { ctx in
                let position = dragPosition ?? state.position(at: ctx.date)
                VStack(spacing: 2) {
                    Slider(
                        value: Binding(get: { position }, set: { dragPosition = $0 }),
                        in: 0...max(item.duration, 1)
                    ) { editing in
                        if !editing, let p = dragPosition {
                            state.seek(to: p)
                            dragPosition = nil
                        }
                    }
                    HStack {
                        Text(Self.format(position))
                        Spacer()
                        Text(Self.format(item.duration))
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }

            HStack {
                control("backward.end.fill") { state.previous() }
                Spacer()
                control("gobackward.10") { state.skip(-10) }
                Spacer()
                Button { state.playPause() } label: {
                    Image(systemName: paused ? "play.circle.fill" : "pause.circle.fill")
                        .font(.system(size: 76))
                }
                Spacer()
                control("goforward.30") { state.skip(30) }
                Spacer()
                control("forward.end.fill") { state.next() }
            }

            HStack(spacing: 12) {
                Button { state.toggleMute() } label: {
                    Image(systemName: muted ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(width: 28)
                }
                Slider(
                    value: Binding(
                        get: { dragVolume ?? Double(session.playState?.volumeLevel ?? 100) },
                        set: { dragVolume = $0 }
                    ),
                    in: 0...100
                ) { editing in
                    if !editing, let v = dragVolume {
                        state.setVolume(Int(v))
                        // Garde la valeur le temps que le serveur la reflète.
                        Task {
                            try? await Task.sleep(for: .seconds(2))
                            dragVolume = nil
                        }
                    }
                }
            }
        }
        .padding(24)
    }

    private func control(_ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title).frame(width: 48, height: 48)
        }
        .foregroundStyle(.primary)
    }

    private static func format(_ seconds: Double) -> String {
        let s = Int(max(0, seconds))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }
}
