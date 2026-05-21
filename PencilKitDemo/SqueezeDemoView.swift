//
//  SqueezeDemoView.swift
//  PencilKitDemo
//
//  Apple Pencil Pro squeeze 데모.
//  - .onPencilSqueeze 와 UIPencilInteractionDelegate 둘 다 사용 가능 ; 본 데모는 UIKit 측 경로를 통해 캡쳐한다
//  - squeeze 단계 (began/changed/ended) 와 hoverPose 표시
//  - "펌프" 시각화: squeeze 가 ended 될 때마다 일정량의 모래가 분사됨
//

import SwiftUI

struct SqueezeDemoView: View {
    @State private var state = PencilInputState()
    @State private var phaseHistory: [PhaseRecord] = []
    @State private var pumpLevel: Double = 0    // 0~1 단계, squeeze 한 번에 +pumpStep
    @State private var sandOutput: Double = 0   // 누적 분사량
    @State private var lastSqueezeAt: Date?
    @State private var swiftUIPhase: String = "—"
    @State private var extraHapticTrigger: Int = 0

    // Squeeze hold 상태
    @State private var isSqueezeHeld: Bool = false
    @State private var heldSince: Date?
    @State private var heldDuration: TimeInterval = 0
    @State private var maxHoldDuration: TimeInterval = 0

    // Parameters
    @State private var pumpStep: Double = 0.25  // squeeze 1회당 펌프 충전
    @State private var leakRate: Double = 0.15  // 초당 자연 누출
    @State private var pumpToSand: Double = 80  // 한 번 분사 시 sand 누적 양
    @State private var extraHapticOnSqueeze: Bool = true
    @State private var pauseDecayWhenHeld: Bool = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            visualization
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onPencilSqueeze { phase in
                    // SwiftUI native modifier — .active 는 누르고 있는 동안 지속 발동.
                    switch phase {
                    case .active:
                        swiftUIPhase = "active"
                        beginHold()
                    case .ended:
                        swiftUIPhase = "ended"
                        endHold()
                    @unknown default:
                        swiftUIPhase = "?"
                    }
                }

            DemoSidePanel(width: 340) {
                parameters
                phaseLog
                PencilInputSummary(state: state)
            }
        }
        .padding(12)
        .navigationTitle("Squeeze")
        .navigationBarTitleDisplayMode(.inline)
        // 시스템이 이미 squeeze 자체 햅틱을 발동하지만, 펌프 누적 피드백을 추가로 줄 수 있음.
        // UIImpactFeedbackGenerator 는 iPad 에서 동작하지 않으므로 SensoryFeedback 사용.
        .sensoryFeedback(.pathComplete, trigger: extraHapticTrigger)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    phaseHistory = []
                    pumpLevel = 0
                    sandOutput = 0
                    maxHoldDuration = 0
                } label: { Label("Reset", systemImage: "arrow.counterclockwise") }
            }
        }
        .onAppear { startTicker() }
    }

    private var visualization: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color(white: 0.08))

                pumpView(geo: geo)

                PencilTrackingView(
                    state: state,
                    onSqueeze: { phase in
                        phaseHistory.insert(.init(phase: phase.rawValue, time: .now), at: 0)
                        if phaseHistory.count > 20 { phaseHistory.removeLast() }

                        // UIKit 경로에서도 hold 추적 (SwiftUI .onPencilSqueeze 와 같이 동작)
                        switch phase {
                        case .began, .changed:
                            beginHold()
                        case .ended:
                            endHold()
                            pumpLevel = min(1, pumpLevel + pumpStep)
                            sandOutput += pumpToSand
                            lastSqueezeAt = .now
                            if extraHapticOnSqueeze { extraHapticTrigger += 1 }
                        case .cancelled, .idle:
                            endHold()
                        }
                    }
                )

                VStack {
                    HStack(alignment: .top) {
                        CanvasHint(title: "Pencil Pro 손잡이를 꽉 쥐어보세요",
                                   subtitle: "꽉 쥐고 있으면 누출이 멈춥니다",
                                   systemImage: "hand.pinch.fill",
                                   tint: .pink)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 6) {
                            StatusChip(text: "SwiftUI: \(swiftUIPhase)",
                                       tint: .pink,
                                       active: swiftUIPhase == "active")
                            StatusChip(text: "UIKit: \(state.squeezePhase.rawValue)",
                                       tint: .pink,
                                       active: state.squeezePhase != .idle)
                            if isSqueezeHeld {
                                StatusChip(text: String(format: "HELD %.2fs", heldDuration),
                                           tint: .yellow,
                                           active: true)
                            }
                        }
                    }
                    Spacer()
                }
                .padding(12)
                .allowsHitTesting(false)

                // 홀드 중에는 펌프 주위에 노란 글로우
                if isSqueezeHeld {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.yellow.opacity(0.6), lineWidth: 3)
                        .padding(2)
                        .allowsHitTesting(false)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func pumpView(geo: GeometryProxy) -> some View {
        let centerX = geo.size.width / 2
        let bottomY = geo.size.height - 80
        return ZStack {
            // 시각 요소 - 터치 가로채면 안 됨
            // 펌프 본체
            VStack(spacing: 0) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(Color.pink.opacity(0.6), lineWidth: 2)
                        .frame(width: 120, height: 240)
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.pink.opacity(0.5).gradient)
                        .frame(width: 108, height: 220 * pumpLevel)
                        .padding(6)
                        .animation(.easeOut(duration: 0.2), value: pumpLevel)
                }
                Rectangle().fill(Color.pink.opacity(0.7)).frame(width: 160, height: 14)
                Rectangle().fill(Color.pink.opacity(0.5)).frame(width: 30, height: 30)
            }
            .position(x: centerX, y: bottomY - 120)

            // 모래 분사 시각화
            Text("sand dispatched")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.8))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(.ultraThinMaterial, in: Capsule())
                .position(x: centerX, y: bottomY + 60)
            Text(String(format: "%.0f g", sandOutput))
                .font(.system(.title2, design: .rounded).bold())
                .foregroundStyle(.white)
                .position(x: centerX, y: bottomY + 100)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var parameters: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("펌프 동작").font(.headline)
            LabeledSlider(title: "Squeeze 당 충전량", value: $pumpStep, range: 0.05...1)
            LabeledSlider(title: "초당 누출", value: $leakRate, range: 0...0.5)
            LabeledSlider(title: "1회 분사량 (g)", value: $pumpToSand, range: 10...300,
                          formatter: { String(format: "%.0f g", $0) })
            Toggle("Squeeze 종료 시 추가 햅틱 (.pathComplete)", isOn: $extraHapticOnSqueeze)
            Text("시스템이 squeeze 누름/뗌 자체에는 별도 햅틱을 이미 발동합니다 (펜이 손에 있을 때). 이 토글은 그 위에 추가 펄스를 한 번 더 얹는 것.")
                .font(.caption).foregroundStyle(.secondary)

            Divider().padding(.vertical, 2)
            Text("Squeeze 홀드").font(.headline)
            Toggle("꽉 쥐고 있는 동안 누출 정지", isOn: $pauseDecayWhenHeld)

            HStack {
                Text("현재 홀드").font(.callout)
                Spacer()
                Text(isSqueezeHeld
                     ? String(format: "%.2fs", heldDuration)
                     : "—")
                    .font(.callout.monospaced())
                    .foregroundStyle(isSqueezeHeld ? Color.yellow : .secondary)
            }
            HStack {
                Text("최장 홀드 기록").font(.callout)
                Spacer()
                Text(String(format: "%.2fs", maxHoldDuration))
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
            }
            Text("Pencil Pro squeeze 는 .began → (.changed) → .ended 흐름이며, .active(SwiftUI) / .changed(UIKit) 가 누르고 있는 동안 발동합니다. 따라서 '꽉 쥐고 유지' 상태를 감지할 수 있습니다.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var phaseLog: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Phase 로그").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(phaseHistory.indices, id: \.self) { i in
                        let r = phaseHistory[i]
                        HStack {
                            Text(r.phase).font(.caption).monospaced().bold()
                                .foregroundStyle(r.phase == "ended" ? .pink : .secondary)
                            Spacer()
                            Text(r.time, style: .time)
                                .font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                }
            }
            .frame(maxHeight: 110)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func startTicker() {
        Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { _ in
            Task { @MainActor in
                // Hold 상태 시 카운터 갱신, 누출은 정지
                if isSqueezeHeld {
                    if let since = heldSince {
                        heldDuration = Date.now.timeIntervalSince(since)
                    }
                    if pauseDecayWhenHeld { return }
                }
                // 자연 누출
                pumpLevel = max(0, pumpLevel - leakRate / 30.0)
            }
        }
    }

    private func beginHold() {
        guard !isSqueezeHeld else { return }
        isSqueezeHeld = true
        heldSince = .now
        heldDuration = 0
    }

    private func endHold() {
        guard isSqueezeHeld else { return }
        if let since = heldSince {
            maxHoldDuration = max(maxHoldDuration,
                                  Date.now.timeIntervalSince(since))
        }
        isSqueezeHeld = false
        heldSince = nil
        heldDuration = 0
    }

    private struct PhaseRecord {
        let phase: String
        let time: Date
    }
}
