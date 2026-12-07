import SwiftUI

public struct IslandDemo: View {
    @State private var reduceMotion = false
    @State private var index = 0
    @State private var replay = UUID()
    @State private var playing = false

    private static let steps: [(status: AgentStatus, duration: Double)] = [
        (.init(.thinking, title: "Thinking", caption: "Devin CLI · Pupil_Geometry_Studio"), 2.4),
        (.init(.planning, title: "Planning", caption: "Mapping notch animations"), 2.2),
        (.init(.reading, title: "Reading files", caption: "IdleArtwork.swift · 219 lines"), 2.0),
        (.init(.writing, title: "Editing files", caption: "NotchActivity.swift"), 3.2),
        (.init(.running, title: "Building", caption: "swift build -c release"), 2.4),
        (.init(.testing, title: "Running tests", caption: "AgentTab · 14 specs"), 2.2),
        (.init(.networking, title: "Looking up info", caption: "Fetching docs"), 2.0),
        (.init(.agents, title: "Working with subagents", caption: "2 parallel workers"), 2.2),
        (.init(.waiting, title: "Waiting for approval", caption: "exec · install-macos.sh"), 2.4),
        (.init(.responding, title: "Responding", caption: "Devin CLI"), 2.0),
        (.init(.complete, title: "Done", caption: "All checks passed"), 2.4),
        (.init(.failed, title: "Command failed", caption: "exit 1"), 2.2)
    ]

    public init() {}

    public var body: some View {
        let status = Self.steps[index].status
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Toggle(isOn: $reduceMotion) {
                    Label("Reduce motion", systemImage: "figure.walk.motion")
                }
                .toggleStyle(.button)
                .accessibilityIdentifier("reduce-motion")
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 15)
            .padding(.vertical, 7)

            ZStack(alignment: .top) {
                if status.phase == .writing {
                    BinaryDrift(reduceMotion: reduceMotion).transition(.opacity)
                }
                AgentIsland(status: status, reduceMotion: reduceMotion)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(.easeInOut(duration: 0.18), value: status.phase == .writing)

            HStack(spacing: 20) {
                Button {
                    playing.toggle()
                    if playing {
                        index = 0
                        replay = UUID()
                    }
                } label: {
                    Label(playing ? "Pause" : "Replay", systemImage: playing ? "pause" : "arrow.counterclockwise")
                }
                .accessibilityIdentifier("replay")

                Button {
                    playing = false
                    index = (index + 1) % Self.steps.count
                } label: {
                    Label("Next status", systemImage: "arrow.right")
                }
                .accessibilityIdentifier("next-status")
            }
            .buttonStyle(.bordered)
            .controlSize(.regular)
            .font(.system(size: 13, weight: .medium))
            .padding(.top, 10)
            .padding(.bottom, 14)
        }
        .foregroundStyle(.black)
        .tint(.black)
        .background(AgentIsland.paper.ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .task(id: playing ? replay : nil) {
            guard playing else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(Self.steps[index].duration))
                } catch {
                    return
                }
                guard index + 1 < Self.steps.count else {
                    playing = false
                    return
                }
                index += 1
            }
        }
    }
}

#Preview {
    IslandDemo()
        .frame(width: 380, height: 380)
}
