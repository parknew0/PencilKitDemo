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

    // Parameters
    @State private var pumpStep: Double = 0.25  // squeeze 1회당 펌프 충전
    @State private var leakRate: Double = 0.15  // 초당 자연 누출
    @State private var pumpToSand: Double = 80  // 한 번 분사 시 sand 누적 양
    @State private var extraHapticOnSqueeze: Bool = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            visualization
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .onPencilSqueeze { phase in
                    // SwiftUI native modifier 도 같이 시연 (UIKit 경로와 중복으로 받음)
                    switch phase {
                    case .active:   swiftUIPhase = "active"
                    case .ended:    swiftUIPhase = "ended"
                    @unknown default: swiftUIPhase = "?"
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
                        if phase == .ended {
                            pumpLevel = min(1, pumpLevel + pumpStep)
                            sandOutput += pumpToSand
                            lastSqueezeAt = .now
                            if extraHapticOnSqueeze { extraHapticTrigger += 1 }
                        }
                    }
                )

                VStack {
                    HStack(alignment: .top) {
                        CanvasHint(title: "Pencil Pro 손잡이를 꽉 쥐어보세요",
                                   subtitle: "Squeeze 마다 펌프가 충전됩니다",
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
                        }
                    }
                    Spacer()
                }
                .padding(12)
                .allowsHitTesting(false)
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
                // 자연 누출
                pumpLevel = max(0, pumpLevel - leakRate / 30.0)
            }
        }
    }

    private struct PhaseRecord {
        let phase: String
        let time: Date
    }
}
