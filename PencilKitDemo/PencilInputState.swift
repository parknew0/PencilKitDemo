//
//  PencilInputState.swift
//  PencilKitDemo
//
//  Apple Pencil Pro 입력 상태를 한 곳에 모아 옵저버블로 노출.
//  각 데모 화면이 같은 상태 객체를 공유하거나 별도로 가질 수 있다.
//

import SwiftUI
import UIKit

@Observable
final class PencilInputState {
    // MARK: - Touch
    var isTouching: Bool = false
    var force: CGFloat = 0
    var maximumPossibleForce: CGFloat = 1
    var altitudeAngle: CGFloat = .pi / 2   // π/2 = 수직, 0 = 화면에 누움
    var azimuthAngle: CGFloat = 0          // 0 ~ 2π, view 좌표계 기준
    var rollAngle: CGFloat = 0             // Pencil Pro barrel roll, -π ~ π
    var location: CGPoint = .zero
    var previousLocation: CGPoint = .zero
    var velocity: CGFloat = 0              // points / sec
    var timestamp: TimeInterval = 0

    // MARK: - Hover (Pencil 2 이상 + Pencil Pro 면 roll 까지)
    var isHovering: Bool = false
    var hoverLocation: CGPoint = .zero
    var hoverZ: CGFloat = 0                // 0에 가까울수록 화면에 가까움
    var hoverAltitudeAngle: CGFloat = .pi / 2
    var hoverAzimuthAngle: CGFloat = 0
    var hoverRollAngle: CGFloat = 0

    // MARK: - Squeeze (Pencil Pro 전용)
    var squeezePhase: SqueezePhase = .idle
    var squeezeCount: Int = 0
    var lastSqueezeTimestamp: TimeInterval = 0

    // MARK: - Double tap (Pencil 2 / Pro)
    var doubleTapCount: Int = 0

    // MARK: - Touch analytics
    var coalescedTouchCount: Int = 0       // 최근 이벤트의 coalesced touches 수
    var predictedTouchCount: Int = 0       // 최근 이벤트의 predicted touches 수
    var touchType: TouchTypeLabel = .none

    enum SqueezePhase: String, CaseIterable {
        case idle, began, changed, ended, cancelled
    }

    enum TouchTypeLabel: String {
        case none, finger, pencil, indirect
        static func from(_ type: UITouch.TouchType) -> TouchTypeLabel {
            switch type {
            case .direct: return .finger
            case .pencil: return .pencil
            case .indirect, .indirectPointer: return .indirect
            @unknown default: return .none
            }
        }
    }

    // MARK: - Helpers

    var normalizedForce: CGFloat {
        guard maximumPossibleForce > 0 else { return 0 }
        return min(max(force / maximumPossibleForce, 0), 1)
    }

    var altitudeDegrees: Double { Double(altitudeAngle) * 180 / .pi }
    var azimuthDegrees: Double { Double(azimuthAngle) * 180 / .pi }
    var rollDegrees: Double { Double(rollAngle) * 180 / .pi }
    var hoverAltitudeDegrees: Double { Double(hoverAltitudeAngle) * 180 / .pi }
    var hoverAzimuthDegrees: Double { Double(hoverAzimuthAngle) * 180 / .pi }
    var hoverRollDegrees: Double { Double(hoverRollAngle) * 180 / .pi }
}
