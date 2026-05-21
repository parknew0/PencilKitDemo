//
//  StatusPanel.swift
//  PencilKitDemo
//
//  공통 UI 컴포넌트: 펜슬 입력값을 실시간 표시하는 패널과 슬라이더.
//

import SwiftUI

struct ValueRow: View {
    let label: String
    let value: String
    var systemImage: String? = nil
    var highlight: Bool = false

    var body: some View {
        HStack(spacing: 8) {
            if let systemImage {
                Image(systemName: systemImage)
                    .frame(width: 16)
                    .foregroundStyle(.secondary)
            }
            Text(label)
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(highlight ? Color.accentColor : .primary)
        }
    }
}

struct Bar: View {
    let value: CGFloat      // 0...1
    var tint: Color = .accentColor
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(tint.gradient)
                    .frame(width: geo.size.width * max(0, min(value, 1)))
            }
        }
        .frame(height: height)
    }
}

struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 0
    var formatter: (Double) -> String = { String(format: "%.2f", $0) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.callout)
                Spacer()
                Text(formatter(value))
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            if step > 0 {
                Slider(value: $value, in: range, step: step)
            } else {
                Slider(value: $value, in: range)
            }
        }
    }
}

/// 데모 화면에서 공통으로 쓰는 우측 레이아웃 컨테이너.
/// - HStack 중앙 정렬 문제로 슬라이더 패널이 화면 밖으로 밀려나는 것을 막아준다.
/// - 컨텐츠가 길어지면 자동으로 스크롤되며 상단 토글/슬라이더가 항상 접근 가능.
struct DemoSidePanel<Content: View>: View {
    var width: CGFloat = 340
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                content()
            }
            .padding(.vertical, 2)
        }
        .frame(width: width)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

/// 어두운 캔버스 위에서 잘 보이는 안내/상태 박스.
/// `.secondary`/`.tertiary` 가 어두운 배경에서 거의 안 보이는 문제를 해결.
struct CanvasHint: View {
    let title: String
    var subtitle: String? = nil
    var systemImage: String? = nil
    var tint: Color = .white

    var body: some View {
        HStack(spacing: 10) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.system(.title3, design: .rounded))
                    .foregroundStyle(tint)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(tint)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(tint.opacity(0.75))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(
            Capsule().stroke(tint.opacity(0.35), lineWidth: 1)
        )
    }
}

/// 캔버스 코너 등에 작게 박는 상태 칩.
struct StatusChip: View {
    let text: String
    var tint: Color = .white
    var active: Bool = false

    var body: some View {
        Text(text)
            .font(.caption.monospaced())
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(tint.opacity(active ? 0.9 : 0.3), lineWidth: 1))
            .foregroundStyle(tint.opacity(active ? 1 : 0.7))
    }
}

/// 화면 우측에 띄울 펜슬 입력값 상시 패널.
struct PencilInputSummary: View {
    let state: PencilInputState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionTitle("Touch")
            ValueRow(label: "Touching", value: state.isTouching ? "YES" : "NO",
                     systemImage: "hand.point.up.left.fill", highlight: state.isTouching)
            ValueRow(label: "Force",
                     value: String(format: "%.2f / %.1f (%.0f%%)",
                                   state.force, state.maximumPossibleForce,
                                   state.normalizedForce * 100),
                     systemImage: "scribble.variable")
            Bar(value: state.normalizedForce, tint: .orange)
            ValueRow(label: "Altitude", value: String(format: "%.0f°", state.altitudeDegrees),
                     systemImage: "arrow.up.forward")
            ValueRow(label: "Azimuth", value: String(format: "%.0f°", state.azimuthDegrees),
                     systemImage: "compass.drawing")
            ValueRow(label: "Roll",
                     value: String(format: "%.1f°", state.rollDegrees),
                     systemImage: "arrow.triangle.2.circlepath",
                     highlight: abs(state.rollDegrees) > 5)
            ValueRow(label: "Velocity", value: String(format: "%.0f pt/s", state.velocity),
                     systemImage: "speedometer")

            Divider().padding(.vertical, 2)
            sectionTitle("Hover")
            ValueRow(label: "Hovering", value: state.isHovering ? "YES" : "NO",
                     systemImage: "hand.raised.fingers.spread", highlight: state.isHovering)
            ValueRow(label: "Z offset", value: String(format: "%.2f", state.hoverZ),
                     systemImage: "arrow.up.and.down")
            ValueRow(label: "Hover Roll",
                     value: String(format: "%.1f°", state.hoverRollDegrees),
                     systemImage: "arrow.triangle.2.circlepath")

            Divider().padding(.vertical, 2)
            sectionTitle("Pencil Pro")
            ValueRow(label: "Squeeze", value: state.squeezePhase.rawValue.uppercased(),
                     systemImage: "hand.pinch",
                     highlight: state.squeezePhase != .idle)
            ValueRow(label: "Squeeze count", value: "\(state.squeezeCount)",
                     systemImage: "number")
            ValueRow(label: "Double tap", value: "\(state.doubleTapCount)",
                     systemImage: "hand.tap")
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func sectionTitle(_ s: String) -> some View {
        Text(s).font(.caption).foregroundStyle(.secondary).textCase(.uppercase)
    }
}
