//
//  TiltAndRollDemoView.swift
//  PencilKitDemo
//
//  Tilt(altitudeAngle) + Azimuth + Barrel Roll(rollAngle, Pencil Pro 전용) 시각화.
//  - 캔버스에 가상의 "납작 붓"이 펜슬 방향대로 회전하며 자국을 남김
//  - 좌측에 펜슬 3D 표현 (각도에 따라 화면 위에서 기울어지고 굴러감)
//  - 파라미터: 각 축 활성 / 매핑 강도 / 붓 모양
//

import SwiftUI

struct TiltAndRollDemoView: View {
    @State private var state = PencilInputState()
    @State private var strokes: [BrushStroke] = []
    @State private var current: BrushStroke?

    @State private var useAltitude: Bool = true
    @State private var useAzimuth: Bool = true
    @State private var useRoll: Bool = true
    @State private var brushLength: Double = 60
    @State private var brushWidth: Double = 8
    @State private var azimuthInfluence: Double = 1.0
    @State private var rollInfluence: Double = 1.0
    @State private var tiltInfluence: Double = 1.0
    @State private var showHoverPreview: Bool = true
    @State private var hoverPreviewForce: Double = 0.7

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            DemoSidePanel(width: 340) {
                pencilVisualizer
                parameters
                PencilInputSummary(state: state)
            }
        }
        .padding(12)
        .navigationTitle("Tilt & Barrel Roll")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    strokes = []
                } label: {
                    Label("Clear", systemImage: "trash")
                }
            }
        }
    }

    private var canvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.08))

            Canvas { ctx, _ in
                for s in strokes { drawBrush(s, in: &ctx) }
                if let c = current { drawBrush(c, in: &ctx) }
            }

            PencilTrackingView(state: state,
                               onBegan: handleBegan,
                               onMoved: handleMoved,
                               onEnded: handleEnded)

            // 호버 프리뷰 — 펜이 화면 위에 떠 있을 때 닿으면 어떻게 그려질지 미리 표시
            if showHoverPreview {
                hoverBrushPreview
            }

            VStack {
                CanvasHint(title: "납작 붓으로 칠해보세요",
                           subtitle: "호버 시 다음에 그려질 모양이 점선으로 표시됩니다",
                           systemImage: "rotate.3d",
                           tint: .blue)
                    .padding(.top, 12)
                Spacer()
            }
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var hoverBrushPreview: some View {
        if state.isHovering && !state.isTouching {
            let angleRad: Double =
                (useAzimuth ? Double(state.hoverAzimuthAngle) * azimuthInfluence : 0)
              + (useRoll    ? Double(state.hoverRollAngle)    * rollInfluence    : 0)
            let stretch: Double = useAltitude
                ? 1.0 + (1 - Double(state.hoverAltitudeAngle) / (.pi/2)) * tiltInfluence
                : 1.0
            let f = max(0.4, hoverPreviewForce)
            let length = brushLength * stretch * f
            let width  = brushWidth * max(0.5, hoverPreviewForce)

            // Z 거리에 따라 시각적 단서 (가까울수록 또렷, 멀수록 흐림)
            let zNorm = min(1.0, max(0.0, Double(state.hoverZ) / 60.0))
            let baseOpacity = 0.85 - zNorm * 0.5  // 0.85 → 0.35

            ZStack {
                // 채워진 반투명 (납작 붓 모양)
                RoundedRectangle(cornerRadius: width / 2)
                    .fill(Color.cyan.opacity(baseOpacity * 0.18))
                    .frame(width: length, height: width)

                // 외곽선 점선
                RoundedRectangle(cornerRadius: width / 2)
                    .stroke(Color.cyan.opacity(baseOpacity),
                            style: StrokeStyle(lineWidth: 1.5,
                                               lineCap: .round,
                                               dash: [5, 4]))
                    .frame(width: length, height: width)

                // 회전 축 방향 표시 (붓의 긴 쪽)
                Image(systemName: "arrowtriangle.right.fill")
                    .font(.system(size: 8))
                    .foregroundStyle(Color.cyan.opacity(baseOpacity))
                    .offset(x: length / 2 + 4)

                // 중심 점
                Circle()
                    .fill(Color.cyan)
                    .frame(width: 5, height: 5)
            }
            .rotationEffect(.radians(angleRad))
            .position(state.hoverLocation)
            .overlay(
                // hover Z 거리를 보조 라벨로 표시
                Text(String(format: "Z %.0f", state.hoverZ))
                    .font(.caption2.monospaced())
                    .foregroundStyle(Color.cyan.opacity(0.8))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(.ultraThinMaterial, in: Capsule())
                    .position(x: state.hoverLocation.x,
                              y: state.hoverLocation.y - 28)
            )
            .allowsHitTesting(false)
            .animation(.linear(duration: 0.05), value: state.hoverLocation)
            .animation(.linear(duration: 0.05), value: state.hoverAzimuthAngle)
            .animation(.linear(duration: 0.05), value: state.hoverRollAngle)
            .animation(.linear(duration: 0.05), value: state.hoverAltitudeAngle)
        }
    }

    // 펜슬 3D 표현 (CSS 같은 3D 회전을 SwiftUI rotation3DEffect 로 구현)
    private var pencilVisualizer: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Pencil 3D 자세").font(.headline)
            ZStack {
                RoundedRectangle(cornerRadius: 12).fill(Color.blue.opacity(0.15))
                pencilShape
                    .rotation3DEffect(
                        .radians(useRoll ? Double(state.rollAngle * CGFloat(rollInfluence)) : 0),
                        axis: (x: 0, y: 1, z: 0)
                    )
                    .rotation3DEffect(
                        .radians(useAltitude ? (.pi/2 - Double(state.altitudeAngle)) * tiltInfluence : 0),
                        axis: (x: 1, y: 0, z: 0)
                    )
                    .rotationEffect(.radians(useAzimuth
                                             ? Double(state.azimuthAngle) * azimuthInfluence
                                             : 0))
            }
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var pencilShape: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [.white, .gray.opacity(0.6)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 18, height: 160)
                .overlay(
                    Rectangle().fill(.gray.opacity(0.25))
                        .frame(width: 18, height: 4)
                        .offset(y: -50)
                )
            // 펜촉
            Triangle()
                .fill(Color.black.opacity(0.85))
                .frame(width: 18, height: 16)
                .offset(y: 88)
            // 측면 평면 (roll 시 시각적 단서)
            Rectangle()
                .fill(Color.pink.opacity(0.4))
                .frame(width: 3, height: 160)
                .offset(x: 7)
        }
    }

    @ViewBuilder
    private var parameters: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("축 활성").font(.headline)
            Toggle("Tilt (altitudeAngle)", isOn: $useAltitude)
            Toggle("Azimuth (방위각)", isOn: $useAzimuth)
            Toggle("Barrel Roll (Pencil Pro)", isOn: $useRoll)

            Divider().padding(.vertical, 2)
            Text("매핑 강도").font(.headline)
            LabeledSlider(title: "Tilt 영향", value: $tiltInfluence, range: 0...2)
            LabeledSlider(title: "Azimuth 영향", value: $azimuthInfluence, range: 0...2)
            LabeledSlider(title: "Roll 영향", value: $rollInfluence, range: 0...2)

            Divider().padding(.vertical, 2)
            Text("붓 모양").font(.headline)
            LabeledSlider(title: "길이", value: $brushLength, range: 10...140,
                          formatter: { String(format: "%.0f pt", $0) })
            LabeledSlider(title: "두께", value: $brushWidth, range: 1...30,
                          formatter: { String(format: "%.0f pt", $0) })

            Divider().padding(.vertical, 2)
            Text("호버 프리뷰").font(.headline)
            Toggle("호버 시 다음 자국 미리보기", isOn: $showHoverPreview)
            if showHoverPreview {
                LabeledSlider(title: "프리뷰 가정 force",
                              value: $hoverPreviewForce, range: 0.2...1)
                Text("호버는 화면에서 약 1cm 이내. 거리가 멀수록 프리뷰가 흐려집니다.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Brush

    private func handleBegan(_ p: CGPoint, _ f: CGFloat) {
        current = BrushStroke(points: [makeSample(p, f)])
    }
    private func handleMoved(_ p: CGPoint, _ f: CGFloat) {
        current?.points.append(makeSample(p, f))
    }
    private func handleEnded() {
        if let c = current { strokes.append(c) }
        current = nil
    }

    private func makeSample(_ p: CGPoint, _ f: CGFloat) -> BrushSample {
        BrushSample(
            location: p,
            // 납작 붓의 회전 = 펜슬 azimuth + (Pro) barrel roll
            angle: (useAzimuth ? state.azimuthAngle * CGFloat(azimuthInfluence) : 0)
                 + (useRoll ? state.rollAngle * CGFloat(rollInfluence) : 0),
            // tilt 가 클수록 (펜이 누울수록) 붓 폭이 더 넓게 퍼짐
            stretch: useAltitude
                ? CGFloat(1.0 + (1 - Double(state.altitudeAngle) / (.pi/2)) * tiltInfluence)
                : 1.0,
            force: f
        )
    }

    private func drawBrush(_ s: BrushStroke, in ctx: inout GraphicsContext) {
        for sample in s.points {
            let length = CGFloat(brushLength) * sample.stretch * max(0.4, sample.force)
            let width = CGFloat(brushWidth) * max(0.5, sample.force)
            let rect = CGRect(x: -length/2, y: -width/2, width: length, height: width)
            var c = ctx
            c.translateBy(x: sample.location.x, y: sample.location.y)
            c.rotate(by: .radians(Double(sample.angle)))
            c.fill(Path(roundedRect: rect, cornerRadius: width/2),
                   with: .color(.white.opacity(0.18)))
        }
    }
}

struct BrushSample {
    let location: CGPoint
    let angle: CGFloat
    let stretch: CGFloat
    let force: CGFloat
}

struct BrushStroke {
    var points: [BrushSample]
}

struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.closeSubpath()
        return p
    }
}
