//
//  HapticDemoView.swift
//  PencilKitDemo
//
//  Apple Pencil Pro 햅틱 시연.
//  Pencil Pro 내장 햅틱은 CoreHaptics 가 아니라 표준 UIFeedbackGenerator / SensoryFeedback 경로로 라우팅된다.
//  실험적으로 노출할 파라미터:
//    - 햅틱 종류 (Canvas: alignment/pathComplete via SensoryFeedback,
//                Impact: light/medium/heavy/soft/rigid, Selection, Notification)
//    - Impact 의 intensity (0~1)
//    - 자동 반복 주기 (ms)
//    - 입자 크기 → 햅틱 종류 자동 매핑 슬라이더
//

import SwiftUI
import UIKit

enum HapticKind: String, CaseIterable, Identifiable {
    case canvasAlignment = "Canvas · alignment"
    case canvasPathComplete = "Canvas · pathComplete"
    case impactLight = "Impact · light"
    case impactMedium = "Impact · medium"
    case impactHeavy = "Impact · heavy"
    case impactSoft = "Impact · soft"
    case impactRigid = "Impact · rigid"
    case selection = "Selection · changed"
    case notifSuccess = "Notification · success"
    case notifWarning = "Notification · warning"
    case notifError = "Notification · error"
    var id: String { rawValue }
}

struct HapticDemoView: View {
    @State private var state = PencilInputState()
    @State private var selected: HapticKind = .impactMedium
    @State private var intensity: Double = 1.0
    @State private var repeating: Bool = false
    @State private var periodMs: Double = 250
    @State private var sampleSizeMM: Double = 1.0
    @State private var lastFireAt: Date?
    @State private var fireCount: Int = 0
    @State private var triggerOnDraw: Bool = true
    @State private var triggerEveryNPoints: Double = 8
    @State private var alignmentTrigger: Int = 0
    @State private var pathCompleteTrigger: Int = 0
    @State private var pointAccumulator: Int = 0
    @State private var timer: Timer?

    private let impactLight = UIImpactFeedbackGenerator(style: .light)
    private let impactMedium = UIImpactFeedbackGenerator(style: .medium)
    private let impactHeavy = UIImpactFeedbackGenerator(style: .heavy)
    private let impactSoft = UIImpactFeedbackGenerator(style: .soft)
    private let impactRigid = UIImpactFeedbackGenerator(style: .rigid)
    private let selectionGen = UISelectionFeedbackGenerator()
    private let notifGen = UINotificationFeedbackGenerator()

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            DemoSidePanel(width: 360) {
                manualSection
                paramSection
                particleSection
                PencilInputSummary(state: state)
            }
        }
        .padding(12)
        .navigationTitle("Haptic")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.alignment, trigger: alignmentTrigger)
        .sensoryFeedback(.pathComplete, trigger: pathCompleteTrigger)
        .onAppear {
            impactLight.prepare(); impactMedium.prepare(); impactHeavy.prepare()
            impactSoft.prepare(); impactRigid.prepare()
            selectionGen.prepare(); notifGen.prepare()
        }
        .onChange(of: repeating) { _, on in
            timer?.invalidate(); timer = nil
            guard on else { return }
            timer = Timer.scheduledTimer(withTimeInterval: max(0.01, periodMs / 1000),
                                         repeats: true) { _ in
                Task { @MainActor in fire(selected) }
            }
        }
        .onChange(of: periodMs) { _, _ in
            if repeating { repeating = false; repeating = true }
        }
        .onDisappear { timer?.invalidate() }
    }

    private var canvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.08))

            VStack(spacing: 14) {
                CanvasHint(title: "펜으로 캔버스를 그어보세요",
                           subtitle: "실기기 Pencil Pro 에서만 손잡이에서 햅틱이 느껴집니다",
                           systemImage: "waveform.path",
                           tint: .purple)

                VStack(spacing: 4) {
                    Text("최근 발동")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Text("\(fireCount) 회")
                        .font(.system(.largeTitle, design: .rounded).bold())
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    if let t = lastFireAt {
                        Text(t, style: .time)
                            .font(.caption2.monospaced())
                            .foregroundStyle(.white.opacity(0.6))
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

            PencilTrackingView(state: state,
                               onMoved: { _, _ in
                                   guard triggerOnDraw else { return }
                                   pointAccumulator += 1
                                   if pointAccumulator >= Int(triggerEveryNPoints) {
                                       pointAccumulator = 0
                                       fire(selected)
                                   }
                               })
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("수동 트리거").font(.headline)
            Picker("종류", selection: $selected) {
                ForEach(HapticKind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)

            Button {
                fire(selected)
            } label: {
                Label("한 번 발동", systemImage: "bolt.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var paramSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("주기 · 세기").font(.headline)
            LabeledSlider(title: "Impact intensity (0~1)",
                          value: $intensity, range: 0...1)
            LabeledSlider(title: "반복 주기", value: $periodMs, range: 20...1500,
                          formatter: { String(format: "%.0f ms", $0) })
            Toggle("주기적으로 반복 발동", isOn: $repeating)
            Toggle("그릴 때 자동 발동", isOn: $triggerOnDraw)
            if triggerOnDraw {
                LabeledSlider(title: "N 포인트마다 1회",
                              value: $triggerEveryNPoints, range: 1...30,
                              step: 1,
                              formatter: { String(format: "%.0f", $0) })
            }
            Text("결론: Pencil Pro 햅틱 = CoreHaptics 불가, 위 11종 프리셋 + Impact intensity 만 노출. 진동 길이는 직접 조절 불가; 주기는 사용자 타이머로 조절 (대략 30 ms 이하는 시스템이 병합).")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var particleSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("입자 크기 → 햅틱 매핑").font(.headline)
            LabeledSlider(title: "샘플 입자 크기",
                          value: $sampleSizeMM, range: 0.1...5,
                          formatter: { String(format: "%.2f mm", $0) })
            HStack {
                Text("자동 선택").font(.callout)
                Spacer()
                Text(mapSizeToHaptic(sampleSizeMM).rawValue)
                    .font(.callout).monospaced()
                    .foregroundStyle(Color.accentColor)
            }
            Button {
                fire(mapSizeToHaptic(sampleSizeMM))
            } label: {
                Label("매핑된 햅틱 발동", systemImage: "circle.dotted")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func mapSizeToHaptic(_ mm: Double) -> HapticKind {
        switch mm {
        case ..<0.3: return .selection
        case ..<0.8: return .impactSoft
        case ..<1.5: return .impactLight
        case ..<2.5: return .impactMedium
        case ..<3.5: return .impactHeavy
        default:     return .impactRigid
        }
    }

    private func fire(_ kind: HapticKind) {
        fireCount += 1
        lastFireAt = .now
        switch kind {
        case .canvasAlignment:
            alignmentTrigger += 1
        case .canvasPathComplete:
            pathCompleteTrigger += 1
        case .impactLight:
            impactLight.impactOccurred(intensity: intensity)
        case .impactMedium:
            impactMedium.impactOccurred(intensity: intensity)
        case .impactHeavy:
            impactHeavy.impactOccurred(intensity: intensity)
        case .impactSoft:
            impactSoft.impactOccurred(intensity: intensity)
        case .impactRigid:
            impactRigid.impactOccurred(intensity: intensity)
        case .selection:
            selectionGen.selectionChanged()
        case .notifSuccess:
            notifGen.notificationOccurred(.success)
        case .notifWarning:
            notifGen.notificationOccurred(.warning)
        case .notifError:
            notifGen.notificationOccurred(.error)
        }
    }
}
