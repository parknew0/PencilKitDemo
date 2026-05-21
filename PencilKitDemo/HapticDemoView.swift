//
//  HapticDemoView.swift
//  PencilKitDemo
//
//  Apple Pencil Pro 햅틱의 실제 한계와 가능 범위를 시연하는 화면.
//
//  ⚠️ 중요한 사실:
//   - iPad 본체에는 햅틱 모터가 없다. UIImpactFeedbackGenerator,
//     UISelectionFeedbackGenerator, UINotificationFeedbackGenerator,
//     CoreHaptics 는 iPad 에서 아무 일도 안 한다.
//   - Apple Pencil Pro 의 손잡이 햅틱 엔진은 시스템이 라우팅하며,
//     앱에서 노출되는 종류는 단 2개:
//       · .alignment   — 가이드 라인에 스냅된 느낌 (짧고 가벼움)
//       · .pathComplete — 도형/스트로크 완성 느낌 (조금 더 또렷)
//   - UIKit  : UICanvasFeedbackGenerator(view:) → alignmentOccurred / pathCompleted
//   - SwiftUI: .sensoryFeedback(.alignment / .pathComplete, trigger:)
//   - 진동 세기·길이는 조절 불가. 시스템 고정값.
//   - 펜이 화면에 닿아 있을 때만 펜으로 라우팅된다. 손가락 입력으로는
//     펜에서 안 울린다 (Pencil 펌웨어 자체가 차단).
//   - 시스템 스퀴즈/더블탭 햅틱은 OS 가 알아서 발동하는 별개 경로.
//
//  → 게임의 "입자 크기에 따라 세기 조절" 은 직접적으로 불가능.
//    대신 종류 선택 + 발동 빈도/연사 횟수로 시뮬레이션해야 한다.
//

import SwiftUI
import UIKit
import AudioToolbox

enum PencilHapticKind: String, CaseIterable, Identifiable {
    case alignment    = ".alignment"
    case pathComplete = ".pathComplete"
    var id: String { rawValue }

    var description: String {
        switch self {
        case .alignment:    return "짧고 가벼운 클릭"
        case .pathComplete: return "조금 더 또렷한 펄스"
        }
    }
}

/// iPad 본체 햅틱 모터가 없으므로 오디오/시각으로 대체하는 채널 종류.
enum IPadAudioKind: String, CaseIterable, Identifiable {
    case tock     = "Tock (1104)"
    case tink     = "Tink (1103)"
    case pop      = "Pop (1057)"
    case beep     = "Beep (1255)"
    case ping     = "Ping (1306)"
    case keyType  = "Type (1305)"
    var id: String { rawValue }

    var soundID: SystemSoundID {
        switch self {
        case .tock:    return 1104
        case .tink:    return 1103
        case .pop:     return 1057
        case .beep:    return 1255
        case .ping:    return 1306
        case .keyType: return 1305
        }
    }
}

struct HapticDemoView: View {
    @State private var state = PencilInputState()

    @State private var selected: PencilHapticKind = .pathComplete
    @State private var alignmentTrigger: Int = 0
    @State private var pathCompleteTrigger: Int = 0

    @State private var fireCount: Int = 0
    @State private var lastFireAt: Date?
    @State private var lastFireSource: FireSource = .none
    @State private var lastFireKind: PencilHapticKind = .pathComplete

    // 반복 발동
    @State private var repeating: Bool = false
    @State private var periodMs: Double = 120
    @State private var timer: Timer?

    // 드로잉 자동 발동
    @State private var triggerOnBegin: Bool = true
    @State private var triggerOnDraw: Bool = true
    @State private var triggerEveryNPoints: Double = 2
    @State private var pointAccumulator: Int = 0

    // 입자 크기 매핑
    @State private var sampleSizeMM: Double = 1.0

    // iPad 본체 피드백 (햅틱 모터가 없으므로 오디오 + 시각으로 대체)
    @State private var iPadAudioOn: Bool = false
    @State private var iPadAudioKind: IPadAudioKind = .tock
    @State private var iPadFlashOn: Bool = false
    @State private var iPadFlashColor: Color = .purple
    @State private var flashOpacity: Double = 0

    enum FireSource: String {
        case none = "—"
        case pencilBegin = "PENCIL BEGIN"
        case pencilDraw  = "PENCIL DRAW"
        case button      = "BUTTON"
        case timer       = "TIMER"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            DemoSidePanel(width: 380) {
                truthSection
                manualSection
                iPadFeedbackSection
                repeatSection
                drawSection
                particleSection
                PencilInputSummary(state: state)
            }
        }
        .padding(12)
        .navigationTitle("Haptic")
        .navigationBarTitleDisplayMode(.inline)
        // ⬇︎ Pencil Pro 에서 동작하는 두 가지 햅틱
        .sensoryFeedback(.alignment, trigger: alignmentTrigger)
        .sensoryFeedback(.pathComplete, trigger: pathCompleteTrigger)
        .onChange(of: repeating) { _, on in
            timer?.invalidate(); timer = nil
            guard on else { return }
            timer = Timer.scheduledTimer(withTimeInterval: max(0.02, periodMs / 1000),
                                         repeats: true) { _ in
                Task { @MainActor in fire(selected, source: .timer) }
            }
        }
        .onChange(of: periodMs) { _, _ in
            if repeating { repeating = false; repeating = true }
        }
        .onDisappear { timer?.invalidate() }
    }

    // MARK: - Canvas

    private var canvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.08))

            // iPad 본체 시각 플래시 (햅틱 대체)
            RoundedRectangle(cornerRadius: 16)
                .fill(iPadFlashColor.opacity(flashOpacity * 0.45))
                .allowsHitTesting(false)

            VStack(spacing: 14) {
                CanvasHint(title: "Pencil 끝이 화면에 닿아 있어야 펜에서 울립니다",
                           subtitle: "손가락 탭 / 펜 호버 상태에서는 안 울립니다",
                           systemImage: "hand.draw.fill",
                           tint: .purple)

                VStack(spacing: 4) {
                    Text("최근 발동")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("\(fireCount) 회")
                        .font(.system(.largeTitle, design: .rounded).bold())
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    HStack(spacing: 6) {
                        Text(lastFireKind.rawValue)
                            .font(.caption.monospaced().bold())
                            .foregroundStyle(Color.purple)
                        Text("·")
                            .foregroundStyle(.white.opacity(0.4))
                        Text(lastFireSource.rawValue)
                            .font(.caption.monospaced())
                            .foregroundStyle(
                                (lastFireSource == .pencilBegin || lastFireSource == .pencilDraw)
                                ? Color.green : .white.opacity(0.6))
                    }
                    if let t = lastFireAt {
                        Text(t, style: .time)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                .padding(.horizontal, 22).padding(.vertical, 14)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.purple.opacity(0.4), lineWidth: 1)
                )
            }
            .allowsHitTesting(false)

            PencilTrackingView(
                state: state,
                onBegan: { _, _ in
                    pointAccumulator = 0
                    if triggerOnBegin { fire(selected, source: .pencilBegin) }
                },
                onMoved: { _, _ in
                    guard triggerOnDraw else { return }
                    pointAccumulator += 1
                    if pointAccumulator >= Int(triggerEveryNPoints) {
                        pointAccumulator = 0
                        fire(selected, source: .pencilDraw)
                    }
                })
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Side panel sections

    @ViewBuilder
    private var truthSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Pencil Pro 햅틱 — 실제 한계").font(.headline)
            row(ok: true,  "Pencil Pro 가 화면 접촉 중일 때 .alignment / .pathComplete 만 발동")
            row(ok: true,  "발동 빈도로 '연속 진동' 시뮬레이션 가능 (~20 ms 이상 간격)")
            row(ok: false, "iPad 본체에서는 어떤 햅틱도 안 울림 (Taptic Engine 없음)")
            row(ok: false, "진동 세기 / 길이 / 파형 조절 불가 — 시스템 고정값")
            row(ok: false, "CoreHaptics, UIImpactFeedbackGenerator 등 일반 햅틱 API 동작 안 함")
            row(ok: false, "손가락 입력으로는 펜에서 안 울림 (Pencil 펌웨어가 차단)")
            row(ok: false, "원안 \"입자 크기에 따라 진동 세기 조절\" 직접 매핑 불가 — 종류·빈도로 우회")
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func row(ok: Bool, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(ok ? Color.green : Color.red)
                .font(.caption)
            Text(text).font(.caption)
        }
    }

    @ViewBuilder
    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("수동 트리거").font(.headline)
            Picker("종류", selection: $selected) {
                ForEach(PencilHapticKind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)

            Text(selected.description)
                .font(.caption).foregroundStyle(.secondary)

            Button {
                fire(selected, source: .button)
            } label: {
                Label("발동", systemImage: "bolt.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(.purple)

            Text("이 버튼을 손가락으로 누르면 펜에서 안 울립니다. Pencil 끝으로 화면을 누른 채 발동시켜야 펜에서 느껴집니다. (펜 끝으로 버튼을 누르는 것도 OK)")
                .font(.caption).foregroundStyle(.orange)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var iPadFeedbackSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "ipad").foregroundStyle(Color.cyan)
                Text("iPad 본체 피드백").font(.headline)
            }
            Text("iPad 본체에는 햅틱 모터가 없습니다. 대신 스피커 클릭 사운드 + 화면 플래시로 '본체 피드백' 을 시뮬레이션합니다. 펜 햅틱과 동시에 발동 가능.")
                .font(.caption).foregroundStyle(.secondary)

            Toggle("스피커 클릭 사운드", isOn: $iPadAudioOn)
            if iPadAudioOn {
                Picker("사운드", selection: $iPadAudioKind) {
                    ForEach(IPadAudioKind.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.menu)
                Button {
                    AudioServicesPlaySystemSound(iPadAudioKind.soundID)
                } label: {
                    Label("사운드 미리듣기", systemImage: "speaker.wave.2")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            Divider().padding(.vertical, 2)

            Toggle("화면 플래시", isOn: $iPadFlashOn)
            if iPadFlashOn {
                HStack(spacing: 8) {
                    Text("색").font(.callout)
                    ForEach([Color.purple, .cyan, .yellow, .green, .red, .white], id: \.self) { c in
                        Circle()
                            .fill(c)
                            .frame(width: 22, height: 22)
                            .overlay(
                                Circle().stroke(.white,
                                                lineWidth: c == iPadFlashColor ? 2 : 0)
                            )
                            .onTapGesture { iPadFlashColor = c }
                    }
                }
            }
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var repeatSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("연속 진동 시뮬레이션").font(.headline)
            LabeledSlider(title: "발동 주기",
                          value: $periodMs, range: 20...500,
                          formatter: { String(format: "%.0f ms", $0) })
            Toggle("주기 발동", isOn: $repeating)
            Text("'스퀴즈처럼 퉁퉁 연속' 은 펜이 화면에 닿아 있는 동안에만 가능. 떨어지는 순간 펜에서 끊깁니다. 20 ms 이하는 시스템이 묶어버립니다.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var drawSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("그릴 때 자동 발동").font(.headline)
            Toggle("펜 닿는 순간 즉시", isOn: $triggerOnBegin)
            Toggle("그리는 동안 연속", isOn: $triggerOnDraw)
            if triggerOnDraw {
                LabeledSlider(title: "N 포인트마다 1회 (1 = 매 샘플)",
                              value: $triggerEveryNPoints,
                              range: 1...20, step: 1,
                              formatter: { String(format: "%.0f", $0) })
            }
            Text("게임에서 '모래 털기' 처럼 연속 진동이 필요하다면 이 방식이 가장 자연스럽습니다.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var particleSection: some View {
        let mapping = mapSize(sampleSizeMM)
        VStack(alignment: .leading, spacing: 10) {
            Text("입자 크기 → 햅틱 매핑").font(.headline)
            LabeledSlider(title: "샘플 입자 크기", value: $sampleSizeMM,
                          range: 0.1...5,
                          formatter: { String(format: "%.2f mm", $0) })
            HStack {
                Text("매핑").font(.callout)
                Spacer()
                Text("\(mapping.kind.rawValue) × \(mapping.repeats)회 @ \(Int(mapping.intervalMs))ms")
                    .font(.caption.monospaced())
                    .foregroundStyle(Color.purple)
            }
            Button {
                burst(mapping)
            } label: {
                Label("매핑 발동 (버스트)", systemImage: "circle.dotted")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            Text("세기 조절이 불가능하므로 '큰 입자 = 강한 진동' 을 '큰 입자 = pathComplete + 짧은 간격 연사' 식으로 대체합니다. 실제 게임에서는 onMoved 안에서 호출.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Mapping helpers

    private struct ParticleHaptic {
        let kind: PencilHapticKind
        let repeats: Int
        let intervalMs: Double
    }

    private func mapSize(_ mm: Double) -> ParticleHaptic {
        switch mm {
        case ..<0.5: return .init(kind: .alignment,    repeats: 1, intervalMs: 0)
        case ..<1.2: return .init(kind: .alignment,    repeats: 2, intervalMs: 70)
        case ..<2.0: return .init(kind: .pathComplete, repeats: 1, intervalMs: 0)
        case ..<3.0: return .init(kind: .pathComplete, repeats: 2, intervalMs: 70)
        case ..<4.0: return .init(kind: .pathComplete, repeats: 3, intervalMs: 60)
        default:     return .init(kind: .pathComplete, repeats: 5, intervalMs: 55)
        }
    }

    private func burst(_ h: ParticleHaptic) {
        for i in 0..<h.repeats {
            let delay = Double(i) * h.intervalMs / 1000
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                fire(h.kind, source: .button)
            }
        }
    }

    // MARK: - Fire

    private func fire(_ kind: PencilHapticKind, source: FireSource) {
        fireCount += 1
        lastFireAt = .now
        lastFireSource = source
        lastFireKind = kind

        // Pencil 햅틱 (.alignment / .pathComplete)
        switch kind {
        case .alignment:    alignmentTrigger += 1
        case .pathComplete: pathCompleteTrigger += 1
        }

        // iPad 본체 오디오 (대체 햅틱)
        if iPadAudioOn {
            AudioServicesPlaySystemSound(iPadAudioKind.soundID)
        }

        // iPad 본체 시각 플래시 (대체 햅틱)
        if iPadFlashOn {
            flashOpacity = 1.0
            withAnimation(.easeOut(duration: 0.18)) {
                flashOpacity = 0
            }
        }
    }
}
