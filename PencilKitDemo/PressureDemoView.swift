//
//  PressureDemoView.swift
//  PencilKitDemo
//
//  필압 데모.
//  - 캔버스에서 그리면 force 값으로 선 두께/투명도가 결정됨
//  - 매핑 곡선(linear/exponential/log/stepped)과 감도 임계값, 출력 범위를 조절 가능
//  - "모래 털기" 시뮬레이션: force 가 threshold 를 넘으면 펜 끝에서 입자가 흘러나옴
//

import SwiftUI
import UIKit

enum PressureCurve: String, CaseIterable, Identifiable {
    case linear, expoSoft = "exp²", expoHard = "exp³", logarithmic, stepped5 = "stepped (5)"
    var id: String { rawValue }
    func apply(_ x: CGFloat) -> CGFloat {
        let v = min(max(x, 0), 1)
        switch self {
        case .linear: return v
        case .expoSoft: return v * v
        case .expoHard: return v * v * v
        case .logarithmic:
            return v == 0 ? 0 : CGFloat(log10(1 + 9 * Double(v)))
        case .stepped5:
            return (round(v * 4)) / 4
        }
    }
}

struct PressureDemoView: View {
    @State private var state = PencilInputState()
    @State private var strokes: [PressureStroke] = []
    @State private var current: PressureStroke?
    @State private var sandParticles: [SandParticle] = []
    @State private var timer: Timer?

    // Parameters
    @State private var minSize: Double = 2
    @State private var maxSize: Double = 60
    @State private var curve: PressureCurve = .expoSoft
    @State private var minOpacity: Double = 0.2
    @State private var maxOpacity: Double = 1.0
    @State private var threshold: Double = 0.05   // 이 이하 force 는 입력 무시
    @State private var sandThreshold: Double = 0.3
    @State private var sandRate: Double = 8       // particles per frame at full force

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            DemoSidePanel(width: 320) {
                parameters
                PencilInputSummary(state: state)
            }
        }
        .padding(12)
        .navigationTitle("Pressure")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    strokes = []
                    sandParticles = []
                } label: {
                    Label("Clear", systemImage: "trash")
                }
            }
        }
        .onAppear {
            timer = Timer.scheduledTimer(withTimeInterval: 1.0/60, repeats: true) { _ in
                Task { @MainActor in tickSand() }
            }
        }
        .onDisappear { timer?.invalidate() }
    }

    private var canvas: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color(white: 0.08))

            Canvas { ctx, size in
                for s in strokes { drawStroke(s, in: &ctx) }
                if let c = current { drawStroke(c, in: &ctx) }
                for p in sandParticles {
                    var c = ctx
                    c.opacity = p.opacity
                    c.fill(Path(ellipseIn: CGRect(x: p.position.x - p.size/2,
                                                  y: p.position.y - p.size/2,
                                                  width: p.size, height: p.size)),
                           with: .color(.yellow))
                }
            }

            PencilTrackingView(state: state,
                               onBegan: handleBegan,
                               onMoved: handleMoved,
                               onEnded: handleEnded)

            VStack {
                CanvasHint(title: "필압으로 그려보세요",
                           subtitle: "임계값을 넘으면 모래 입자가 떨어집니다",
                           systemImage: "scribble.variable",
                           tint: .orange)
                    .padding(.top, 12)
                Spacer()
            }
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private var parameters: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("브러시").font(.headline)
            LabeledSlider(title: "최소 크기", value: $minSize, range: 1...30,
                          formatter: { String(format: "%.0f pt", $0) })
            LabeledSlider(title: "최대 크기", value: $maxSize, range: 10...120,
                          formatter: { String(format: "%.0f pt", $0) })
            LabeledSlider(title: "최소 투명도", value: $minOpacity, range: 0...1)
            LabeledSlider(title: "최대 투명도", value: $maxOpacity, range: 0...1)

            HStack {
                Text("압력 → 크기 곡선").font(.callout)
                Spacer()
                Picker("", selection: $curve) {
                    ForEach(PressureCurve.allCases) { c in
                        Text(c.rawValue).tag(c)
                    }
                }
                .pickerStyle(.menu)
            }

            LabeledSlider(title: "최소 감도 (이하 무시)", value: $threshold,
                          range: 0...0.5)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))

        VStack(alignment: .leading, spacing: 10) {
            Text("모래 털기 시뮬레이션").font(.headline)
            LabeledSlider(title: "발동 임계 force", value: $sandThreshold,
                          range: 0...1)
            LabeledSlider(title: "분당 입자 (max force)",
                          value: $sandRate, range: 1...40,
                          formatter: { String(format: "%.0f / frame", $0) })
            Text("force 가 임계값을 넘으면 펜 끝에서 모래 입자가 떨어지며, 압력에 비례해 양이 커집니다.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Stroke handling

    private func handleBegan(_ point: CGPoint, _ force: CGFloat) {
        guard force >= threshold else { return }
        current = PressureStroke(points: [.init(location: point, force: mappedForce(force))])
    }

    private func handleMoved(_ point: CGPoint, _ force: CGFloat) {
        guard force >= threshold else { return }
        current?.points.append(.init(location: point, force: mappedForce(force)))
    }

    private func handleEnded() {
        if let c = current { strokes.append(c) }
        current = nil
    }

    private func mappedForce(_ f: CGFloat) -> CGFloat { curve.apply(f) }

    private func drawStroke(_ s: PressureStroke, in ctx: inout GraphicsContext) {
        for i in 1..<s.points.count {
            let a = s.points[i - 1]
            let b = s.points[i]
            let size = minSize + (maxSize - minSize) * Double(b.force)
            let opacity = minOpacity + (maxOpacity - minOpacity) * Double(b.force)
            var c = ctx
            c.opacity = opacity
            var path = Path()
            path.move(to: a.location)
            path.addLine(to: b.location)
            c.stroke(path, with: .color(.white),
                     style: StrokeStyle(lineWidth: CGFloat(size), lineCap: .round, lineJoin: .round))
        }
    }

    // MARK: - Sand simulation

    private func tickSand() {
        // Gravity + lifetime
        for i in sandParticles.indices {
            sandParticles[i].velocity.dy += 0.25
            sandParticles[i].position.x += sandParticles[i].velocity.dx
            sandParticles[i].position.y += sandParticles[i].velocity.dy
            sandParticles[i].age += 1
            sandParticles[i].opacity = max(0, 1 - Double(sandParticles[i].age) / 90.0)
        }
        sandParticles.removeAll { $0.age > 90 || $0.position.y > 2000 }

        if state.isTouching {
            let mapped = mappedForce(state.normalizedForce)
            if Double(state.normalizedForce) >= sandThreshold {
                let count = Int(Double(mapped) * sandRate)
                for _ in 0..<count {
                    let jitterX = CGFloat.random(in: -8...8)
                    let jitterY = CGFloat.random(in: 0...4)
                    let vx = CGFloat.random(in: -1.2...1.2)
                    let vy = CGFloat.random(in: 0.5...2.0)
                    sandParticles.append(SandParticle(
                        position: CGPoint(x: state.location.x + jitterX,
                                          y: state.location.y + jitterY),
                        velocity: CGVector(dx: vx, dy: vy),
                        size: CGFloat.random(in: 2...4 + mapped * 4)))
                }
            }
        }
    }
}

private struct PressureStroke {
    struct Point { let location: CGPoint; let force: CGFloat }
    var points: [Point]
}

private struct SandParticle {
    var position: CGPoint
    var velocity: CGVector
    var size: CGFloat
    var age: Int = 0
    var opacity: Double = 1
}
