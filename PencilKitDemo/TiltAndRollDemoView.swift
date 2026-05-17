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

            VStack {
                CanvasHint(title: "납작 붓으로 칠해보세요",
                           subtitle: "Pencil 을 굴리고 기울이면 붓 자국이 변합니다",
                           systemImage: "rotate.3d",
                           tint: .blue)
                    .padding(.top, 12)
                Spacer()
            }
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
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
