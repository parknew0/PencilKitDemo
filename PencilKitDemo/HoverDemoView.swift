//
//  HoverDemoView.swift
//  PencilKitDemo
//
//  Hover 데모.
//  - Pencil 2 이상은 hover 가능 ; Pencil Pro 는 hover 중에 roll 까지 잡힌다
//  - 호버 위치/거리/azimuth/altitude/roll 실시간 표시
//  - 호버 azimuth/roll 을 이용해 가상 "유물 박스" 를 회전시키는 시뮬레이션
//

import SwiftUI

struct HoverDemoView: View {
    @State private var state = PencilInputState()

    @State private var zMax: Double = 50              // 호버 z 표시 범위 상한 (pt)
    @State private var rotateByAzimuth: Bool = true
    @State private var rotateByRoll: Bool = true
    @State private var rotateByTilt: Bool = true
    @State private var rotationGain: Double = 1.0
    @State private var zoomByZ: Bool = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            canvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            DemoSidePanel(width: 340) {
                parameters
                PencilInputSummary(state: state)
            }
        }
        .padding(12)
        .navigationTitle("Hover")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var canvas: some View {
        GeometryReader { geo in
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(Color(white: 0.08))

                // 호버 위치 마커
                if state.isHovering {
                    Circle()
                        .stroke(Color.teal.opacity(0.8), lineWidth: 2)
                        .frame(width: hoverIndicatorSize, height: hoverIndicatorSize)
                        .position(state.hoverLocation)
                        .animation(.linear(duration: 0.05), value: state.hoverLocation)
                    Circle()
                        .fill(Color.teal.opacity(0.25))
                        .frame(width: 12, height: 12)
                        .position(state.hoverLocation)
                }

                // 유물 박스
                artifactBox
                    .position(x: geo.size.width / 2, y: geo.size.height / 2)

                // 안내
                VStack {
                    CanvasHint(
                        title: state.isHovering
                            ? "호버 중"
                            : "Pencil 을 화면 위 1cm 이내로",
                        subtitle: state.isHovering
                            ? "Pencil 을 흔들거나 굴려보세요"
                            : "호버하면 유물이 회전합니다",
                        systemImage: state.isHovering
                            ? "hand.raised.fingers.spread.fill"
                            : "hand.raised.fingers.spread",
                        tint: .teal)
                        .padding(.top, 12)
                    Spacer()
                }

                PencilTrackingView(state: state, allowsFingerInput: false)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var hoverIndicatorSize: CGFloat {
        // 가까울수록 작고 멀수록 크게 (시각적 피드백)
        let z = state.hoverZ
        return min(120, max(20, 20 + z * 1.5))
    }

    private var artifactBox: some View {
        // 가상 유물: 펜슬 hover 시 회전/확대
        let azim = rotateByAzimuth ? Double(state.hoverAzimuthAngle) * rotationGain : 0
        let roll = rotateByRoll ? Double(state.hoverRollAngle) * rotationGain : 0
        let tilt = rotateByTilt
            ? (.pi/2 - Double(state.hoverAltitudeAngle)) * rotationGain : 0
        let scale = zoomByZ ? max(0.6, min(1.6, 1.6 - state.hoverZ / max(zMax, 1))) : 1.0

        return ZStack {
            // 윤곽 (그림자 박스)
            RoundedRectangle(cornerRadius: 18)
                .fill(LinearGradient(colors: [.brown.opacity(0.9), .brown.opacity(0.4)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 160, height: 160)
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(.white.opacity(0.3), lineWidth: 2)
                )
                .shadow(color: .black.opacity(0.5), radius: 10, x: 8, y: 8)
            // 표면 디테일 - 가짜 룬 문자
            VStack(spacing: 6) {
                Image(systemName: "sparkle")
                Image(systemName: "triangle.fill")
                Image(systemName: "diamond")
            }
            .foregroundStyle(.white.opacity(0.6))
        }
        .scaleEffect(scale)
        .rotation3DEffect(.radians(tilt), axis: (x: 1, y: 0, z: 0))
        .rotation3DEffect(.radians(roll), axis: (x: 0, y: 1, z: 0))
        .rotationEffect(.radians(azim))
        .animation(.linear(duration: 0.06), value: state.hoverAzimuthAngle)
        .animation(.linear(duration: 0.06), value: state.hoverRollAngle)
        .animation(.linear(duration: 0.06), value: state.hoverAltitudeAngle)
        .animation(.linear(duration: 0.06), value: state.hoverZ)
    }

    @ViewBuilder
    private var parameters: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("회전 매핑").font(.headline)
            Toggle("Azimuth 로 평면 회전", isOn: $rotateByAzimuth)
            Toggle("Roll 로 좌우 회전 (Pencil Pro)", isOn: $rotateByRoll)
            Toggle("Tilt 로 앞뒤 회전", isOn: $rotateByTilt)
            LabeledSlider(title: "회전 게인", value: $rotationGain, range: 0...3)
            Divider().padding(.vertical, 2)
            Text("거리").font(.headline)
            Toggle("Z 거리로 확대/축소", isOn: $zoomByZ)
            LabeledSlider(title: "Z 표시 한계", value: $zMax, range: 10...200,
                          formatter: { String(format: "%.0f pt", $0) })
            Text("호버 한도는 화면에서 약 1cm 입니다. Pencil Pro 는 hover 중에도 rollAngle 이 전달됩니다 (다른 모델은 0 유지).")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}
