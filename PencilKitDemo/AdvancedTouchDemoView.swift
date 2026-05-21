//
//  AdvancedTouchDemoView.swift
//  PencilKitDemo
//
//  Apple Pencil Pro 의 "예시에 없는" 부가 기능 확인.
//   - Coalesced touches (한 이벤트 안에서 보관된 고주파 샘플)
//   - Predicted touches (저지연 예측 샘플)
//   - Double tap (Pencil 2 / Pro)
//   - Velocity (직접 계산)
//   - Touch type
//

import SwiftUI
import UIKit

struct AdvancedTouchDemoView: View {
    @State private var state = PencilInputState()
    @State private var rawStrokes: [[CGPoint]] = []
    @State private var coalescedStrokes: [[CGPoint]] = []
    @State private var predictedStrokes: [[CGPoint]] = []
    @State private var currentRaw: [CGPoint] = []
    @State private var currentCoalesced: [CGPoint] = []
    @State private var currentPredicted: [CGPoint] = []

    @State private var showRaw: Bool = true
    @State private var showCoalesced: Bool = true
    @State private var showPredicted: Bool = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            DemoSidePanel(width: 340) {
                legend
                params
                PencilInputSummary(state: state)
            }
        }
        .padding(12)
        .navigationTitle("Advanced Touch")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    rawStrokes = []; coalescedStrokes = []; predictedStrokes = []
                } label: { Label("Clear", systemImage: "trash") }
            }
        }
    }

    private var canvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.08))

            Canvas { ctx, _ in
                if showRaw {
                    for s in rawStrokes { draw(s, in: &ctx, color: .white, width: 1.0) }
                    draw(currentRaw, in: &ctx, color: .white, width: 1.0)
                }
                if showCoalesced {
                    for s in coalescedStrokes { draw(s, in: &ctx, color: .green.opacity(0.7), width: 1.0) }
                    draw(currentCoalesced, in: &ctx, color: .green.opacity(0.7), width: 1.0)
                }
                if showPredicted {
                    for s in predictedStrokes { draw(s, in: &ctx, color: .orange, width: 0.6, dashed: true) }
                    draw(currentPredicted, in: &ctx, color: .orange, width: 0.6, dashed: true)
                }
            }

            AdvancedTrackingView(state: state,
                                 onBegin: {
                                     currentRaw = []
                                     currentCoalesced = []
                                     currentPredicted = []
                                 },
                                 onMove: { raw, coalesced, predicted in
                                     currentRaw.append(raw)
                                     currentCoalesced.append(contentsOf: coalesced)
                                     currentPredicted.append(contentsOf: predicted)
                                 },
                                 onEnd: {
                                     if !currentRaw.isEmpty { rawStrokes.append(currentRaw) }
                                     if !currentCoalesced.isEmpty { coalescedStrokes.append(currentCoalesced) }
                                     if !currentPredicted.isEmpty { predictedStrokes.append(currentPredicted) }
                                 })

            VStack {
                CanvasHint(title: "빠르게 그어 보세요",
                           subtitle: "흰=raw · 초록=coalesced · 주황=predicted",
                           systemImage: "dot.radiowaves.left.and.right",
                           tint: .green)
                    .padding(.top, 12)
                Spacer()
            }
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func draw(_ pts: [CGPoint], in ctx: inout GraphicsContext,
                      color: Color, width: CGFloat, dashed: Bool = false) {
        guard pts.count > 1 else { return }
        var path = Path()
        path.move(to: pts[0])
        for p in pts.dropFirst() { path.addLine(to: p) }
        var style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        if dashed { style.dash = [4, 4] }
        ctx.stroke(path, with: .color(color), style: style)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("범례").font(.headline)
            HStack { Circle().fill(.white).frame(width: 10, height: 10); Text("Raw (touchesMoved)") }
            HStack { Circle().fill(.green).frame(width: 10, height: 10); Text("Coalesced (고주파 보간)") }
            HStack { Circle().fill(.orange).frame(width: 10, height: 10); Text("Predicted (저지연 예측)") }
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var params: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("렌더 토글").font(.headline)
            Toggle("Raw 표시", isOn: $showRaw)
            Toggle("Coalesced 표시", isOn: $showCoalesced)
            Toggle("Predicted 표시", isOn: $showPredicted)
            Divider()
            ValueRow(label: "Coalesced/frame", value: "\(state.coalescedTouchCount)")
            ValueRow(label: "Predicted/frame", value: "\(state.predictedTouchCount)")
            ValueRow(label: "Double tap", value: "\(state.doubleTapCount)",
                     highlight: state.doubleTapCount > 0)
            ValueRow(label: "Touch type", value: state.touchType.rawValue)
            Text("Coalesced 개수는 펜슬 입력의 고주파 보간 샘플 수입니다 (보통 4~8). Predicted 는 시스템이 예측한 다음 프레임의 위치이며, 실제 좌표보다 약간 앞서 나가게 그리면 지연이 줄어 보입니다.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct AdvancedTrackingView: UIViewRepresentable {
    let state: PencilInputState
    let onBegin: () -> Void
    let onMove: (CGPoint, [CGPoint], [CGPoint]) -> Void
    let onEnd: () -> Void

    func makeUIView(context: Context) -> AdvUIView {
        let v = AdvUIView()
        v.state = state
        v.onBegin = onBegin
        v.onMove = onMove
        v.onEnd = onEnd
        return v
    }
    func updateUIView(_ uiView: AdvUIView, context: Context) {
        uiView.state = state
        uiView.onBegin = onBegin
        uiView.onMove = onMove
        uiView.onEnd = onEnd
    }
}

final class AdvUIView: UIView, UIPencilInteractionDelegate {
    var state: PencilInputState?
    var onBegin: (() -> Void)?
    var onMove: ((CGPoint, [CGPoint], [CGPoint]) -> Void)?
    var onEnd: (() -> Void)?

    private var lastTimestamp: TimeInterval = 0
    private var lastLocation: CGPoint = .zero

    override init(frame: CGRect) {
        super.init(frame: frame); setup()
    }
    required init?(coder: NSCoder) { super.init(coder: coder); setup() }
    private func setup() {
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        let pi = UIPencilInteraction()
        pi.delegate = self
        addInteraction(pi)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, t.type == .pencil else { return }
        onBegin?()
        forward(t, event: event)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let t = touches.first, t.type == .pencil else { return }
        forward(t, event: event)
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        state?.isTouching = false
        onEnd?()
    }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        state?.isTouching = false
        onEnd?()
    }

    private func forward(_ t: UITouch, event: UIEvent?) {
        guard let state else { return }
        let loc = t.location(in: self)
        let now = t.timestamp
        let dt = now - lastTimestamp
        let dist = hypot(loc.x - lastLocation.x, loc.y - lastLocation.y)

        state.isTouching = true
        state.location = loc
        state.previousLocation = lastLocation
        state.force = t.force
        state.maximumPossibleForce = t.maximumPossibleForce
        state.altitudeAngle = t.altitudeAngle
        state.azimuthAngle = t.azimuthAngle(in: self)
        state.rollAngle = t.rollAngle
        state.velocity = dt > 0.0001 ? dist / CGFloat(dt) : 0
        state.touchType = .pencil

        let coalesced = (event?.coalescedTouches(for: t) ?? []).map { $0.location(in: self) }
        let predicted = (event?.predictedTouches(for: t) ?? []).map { $0.location(in: self) }
        state.coalescedTouchCount = coalesced.count
        state.predictedTouchCount = predicted.count

        onMove?(loc, coalesced, predicted)
        lastTimestamp = now; lastLocation = loc
    }

    func pencilInteraction(_ interaction: UIPencilInteraction,
                           didReceiveTap tap: UIPencilInteraction.Tap) {
        state?.doubleTapCount += 1
    }
    func pencilInteraction(_ interaction: UIPencilInteraction,
                           didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        // 본 데모에서는 사용 안 함 (Squeeze 데모 화면이 따로 있음)
    }
}
