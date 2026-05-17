//
//  ContentView.swift
//  PencilKitDemo
//
//  Apple Pencil Pro 기능 데모 메인 메뉴.
//

import SwiftUI

struct ContentView: View {
    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        PressureDemoView()
                    } label: {
                        DemoRow(
                            icon: "scribble.variable",
                            title: "Pressure (필압)",
                            subtitle: "force → 브러시 크기/투명도/털기 강도 매핑",
                            tint: .orange
                        )
                    }
                    NavigationLink {
                        SqueezeDemoView()
                    } label: {
                        DemoRow(
                            icon: "hand.pinch.fill",
                            title: "Squeeze (스퀴즈)",
                            subtitle: "Pencil Pro 손 펌프 입력 + 단계별 페이즈",
                            tint: .pink
                        )
                    }
                    NavigationLink {
                        HapticDemoView()
                    } label: {
                        DemoRow(
                            icon: "waveform.path",
                            title: "Haptic (햅틱)",
                            subtitle: "Pencil Pro 햅틱은 .alignment / .pathComplete 2종만 가능 — 한계 확인",
                            tint: .purple
                        )
                    }
                    NavigationLink {
                        TiltAndRollDemoView()
                    } label: {
                        DemoRow(
                            icon: "rotate.3d",
                            title: "Tilt & Barrel Roll",
                            subtitle: "altitude / azimuth / rollAngle 실시간 3D 시각화",
                            tint: .blue
                        )
                    }
                    NavigationLink {
                        HoverDemoView()
                    } label: {
                        DemoRow(
                            icon: "hand.raised.fingers.spread.fill",
                            title: "Hover",
                            subtitle: "Z 거리 + 호버 시 roll/azimuth 로 유물 회전 시뮬레이션",
                            tint: .teal
                        )
                    }
                } header: {
                    Text("요청하신 기능")
                }

                Section {
                    NavigationLink {
                        PencilKitCanvasDemoView()
                    } label: {
                        DemoRow(
                            icon: "pencil.and.outline",
                            title: "PencilKit Canvas",
                            subtitle: "PKCanvasView + PKToolPicker 실제 사용 데모",
                            tint: .indigo
                        )
                    }
                    NavigationLink {
                        AdvancedTouchDemoView()
                    } label: {
                        DemoRow(
                            icon: "dot.radiowaves.left.and.right",
                            title: "Advanced Touch",
                            subtitle: "coalesced/predicted touches, double tap, velocity",
                            tint: .green
                        )
                    }
                } header: {
                    Text("추가로 시연")
                }

                Section {
                    Text("실기기(Pencil Pro + iPad) 에서만 모든 기능이 동작합니다. 시뮬레이터에서는 squeeze, roll, hover, haptic 이 동작하지 않습니다.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("주의")
                }
            }
            .navigationTitle("Pencil Pro 기능 데모")
            .listStyle(.sidebar)
        }
    }
}

private struct DemoRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 36, height: 36)
                .background(tint.gradient, in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    ContentView()
}
