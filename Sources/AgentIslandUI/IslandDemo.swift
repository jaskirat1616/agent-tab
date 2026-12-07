import SwiftUI

public struct IslandDemo: View {
    @State private var reduceMotion = false
    @State private var index = 0
    @State private var replay = UUID()
    @State private var playing = false

    private static let steps: [(status: AgentStatus, duration: Double)] = [
        (.init(.thinking, title: "Thinking", caption: "Read app-sidebar.tsx  219 lines"), 3.5),
        (.init(.reading, title: "Reading file", caption: "Read app-sidebar.tsx  219 lines"), 1.5),
        (.init(.reading, title: "Reading file", caption: "Read tooltip.tsx  63 lines"), 2.2),
        (.init(.reading, title: "Reading input.tsx", caption: "Read tooltip.tsx  63 lines"), 1.5),
        (.init(.thinking, title: "Thinking", caption: "Read input.tsx  23 lines"), 2.5),
        (.init(.reading, title: "Reading file", caption: "Read input.tsx  23 lines"), 3.8),
        (.init(.thinking, title: "Thinking", caption: "Read sidebar.tsx  741 lines"), 2.8),
        (.init(.responding, title: "Responding", caption: "Read sidebar.tsx  741 lines"), 1.6),
        (.init(.writing, title: "Creating prototype", caption: "Read sidebar.tsx  741 lines"), 8)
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
