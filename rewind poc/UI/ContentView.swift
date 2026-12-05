import SwiftUI
import UniformTypeIdentifiers

/// Portrait layout: menus / Now Playing on top, click wheel centered below.
struct ContentView: View {
    @Environment(\.theme) private var theme
    @Bindable var model: AppModel

    @ViewBuilder private var screenFrame: some View {
        if let bezel = theme.screenBezel {
            let shape = RoundedRectangle(cornerRadius: theme.screenCorner == 0 ? 0 : theme.screenCorner + 6, style: .continuous)
            shape.fill(bezel)
                .overlay(shape.inset(by: 1).stroke(.black.opacity(0.35), lineWidth: 1))
        }
    }

    static let importTypes: [UTType] = [
        .mp3, .mpeg4Audio, .aiff, .wav, UTType("org.xiph.flac"), UTType("public.aac-audio"), .audio,
    ].compactMap { $0 }

    var body: some View {
        GeometryReader { geo in
            // The wheel is sized first (it's capped by the width on most phones); the display
            // takes everything above it, so Now Playing's artwork can be as large as possible.
            let wheelSize = min(geo.size.width - 72, geo.size.height * 0.45)
            let displayHeight = geo.size.height - wheelSize - 40
            VStack(spacing: 0) {
                DisplayView(model: model)
                    .frame(height: displayHeight - (theme.screenBezel == nil ? 0 : 20))
                    .padding(theme.screenBezel == nil ? 0 : 10)
                    .background { screenFrame }
                    .tutorialAnchor(.display)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                Spacer(minLength: 0)
                ClickWheelView { model.handle($0) }
                    .frame(width: wheelSize, height: wheelSize)
                    .tutorialAnchor(.wheel)
                    .splashReveal(offset: 70, duration: 0.6, curve: (0.2, 0.8, 0.2, 1), delay: 0.12)
                Spacer(minLength: 0)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .overlayPreferenceValue(TutorialAnchorKey.self) { anchors in
                GeometryReader { proxy in
                    if let step = model.tutorial.step,
                       let display = anchors[.display], let wheel = anchors[.wheel] {
                        TutorialOverlay(step: step, displayRect: proxy[display], wheelRect: proxy[wheel]) {
                            model.tutorial.finish()
                        }
                        .transition(.opacity)
                    }
                }
                .animation(.easeInOut(duration: 0.25), value: model.tutorial.isActive)
            }
        }
        .background(
            LinearGradient(colors: theme.body.count > 1 ? theme.body : theme.body + theme.body,
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea())
        .fileImporter(isPresented: $model.showingImporter, allowedContentTypes: Self.importTypes,
                      allowsMultipleSelection: true) { model.handleImport($0) }
        .alert("Search Apple Music", isPresented: $model.showingAppleMusicSearch) {
            TextField("Songs, artists, albums", text: $model.appleMusicSearchText)
                .autocorrectionDisabled()
            Button("Search") { model.searchAppleMusic() }
            Button("Cancel", role: .cancel) {}
        }
        .sheet(isPresented: $model.showingSpotifySearch) {
            SpotifySearchPrompt(text: $model.spotifySearchText) {
                model.searchSpotify()
            }
        }
    }
}

private struct SpotifySearchPrompt: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var text: String
    let search: () -> Void
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 20) {
            Text("Search Spotify")
                .font(.headline)
            HStack {
                TextField("Songs, artists, albums", text: $text)
                    .focused($isFocused)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .onSubmit { submit() }
                if !text.isEmpty {
                    Button {
                        text = ""
                        isFocused = true
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("Clear search")
                }
            }
            .padding(12)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))

            HStack {
                Button("Cancel") { dismiss() }
                Spacer()
                Button("Search") { submit() }
                    .buttonStyle(.borderedProminent)
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding()
        .presentationDetents([.height(190)])
        .onAppear { isFocused = true }
    }

    private func submit() {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        search()
        dismiss()
    }
}

#Preview {
    ContentView(model: .live())
}
