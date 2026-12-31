import SwiftUI

/// The speech bubble with the question and its buttons, and the mascot to the
/// right of it.
struct CheckInView: View {
    let question: CheckInQuestion
    let buttons: [CheckInButton]
    let model: MascotModel
    let close: () -> Void
    let onFirstFrameRendered: @MainActor () -> Void
    @State private var mascotState = MascotState.appearing

    var body: some View {
        HStack(spacing: 0) {
            bubble
                .frame(width: CheckInPanelLayout.bubbleWidth)
            // The right placement turns the mascot to the left, to the bubble.
            MascotView(
                state: mascotState,
                query: "",
                placement: .right,
                model: model,
                onFirstFrameRendered: onFirstFrameRendered
            )
            .frame(
                width: MascotPanelLayout.panelSize.width,
                height: MascotPanelLayout.panelSize.height
            )
        }
        .task {
            try? await Task.sleep(for: .seconds(MascotChoreography.appearDuration))
            mascotState = .idle
        }
    }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Text(question.text)
                    .font(.headline)
                    .lineLimit(4)
                    .help(question.text)
                Spacer(minLength: 0)
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Close")
            }
            if let detail = question.detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack {
                ForEach(buttons, id: \.title) { button in
                    Button(button.title, action: button.perform)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(nsColor: .windowBackgroundColor),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay(alignment: .trailing) {
            // The tail of the bubble points at the mascot.
            Rectangle()
                .fill(Color(nsColor: .windowBackgroundColor))
                .frame(width: 14, height: 14)
                .rotationEffect(.degrees(45))
                .offset(x: 6)
        }
        .shadow(radius: 4)
        .padding(10)
    }
}
