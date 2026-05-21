//
//  PencilTrackingView.swift
//  PencilKitDemo
//
//  Apple Pencil Pro 의 모든 원시 입력값을 캡쳐하는 UIView 래퍼.
//  SwiftUI 의 제스처로는 force/azimuth/altitude/roll 을 동시에 못 받아서
//  UIViewRepresentable 로 raw UITouch 이벤트를 직접 처리한다.
//
//  - touchesBegan/Moved/Ended : force, altitude, azimuth, roll, velocity
//  - UIHoverGestureRecognizer : hover 시 z, altitude, azimuth, roll
//  - UIPencilInteractionDelegate : squeeze, double tap
//

import SwiftUI
import UIKit

struct PencilTrackingView: UIViewRepresentable {
    let state: PencilInputState
    var allowsFingerInput: Bool = false
    var onBegan: ((CGPoint, CGFloat) -> Void)? = nil
    var onMoved: ((CGPoint, CGFloat) -> Void)? = nil
    var onEnded: (() -> Void)? = nil
    var onSqueeze: ((PencilInputState.SqueezePhase) -> Void)? = nil

    func makeUIView(context: Context) -> PencilTrackingUIView {
        let v = PencilTrackingUIView()
        v.state = state
        v.allowsFingerInput = allowsFingerInput
        v.onBegan = onBegan
        v.onMoved = onMoved
        v.onEnded = onEnded
        v.onSqueeze = onSqueeze
        return v
    }

    func updateUIView(_ uiView: PencilTrackingUIView, context: Context) {
        uiView.state = state
        uiView.allowsFingerInput = allowsFingerInput
        uiView.onBegan = onBegan
        uiView.onMoved = onMoved
        uiView.onEnded = onEnded
        uiView.onSqueeze = onSqueeze
    }
}

final class PencilTrackingUIView: UIView, UIPencilInteractionDelegate {
    var state: PencilInputState?
    var allowsFingerInput: Bool = false
    var onBegan: ((CGPoint, CGFloat) -> Void)?
    var onMoved: ((CGPoint, CGFloat) -> Void)?
    var onEnded: (() -> Void)?
    var onSqueeze: ((PencilInputState.SqueezePhase) -> Void)?

    private var lastTimestamp: TimeInterval = 0
    private var lastLocation: CGPoint = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }
    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = .clear
        isMultipleTouchEnabled = false
        isUserInteractionEnabled = true

        let pencil = UIPencilInteraction()
        pencil.delegate = self
        addInteraction(pencil)

        let hover = UIHoverGestureRecognizer(target: self, action: #selector(handleHover(_:)))
        addGestureRecognizer(hover)
    }

    // MARK: - Raw touches

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        guard allowsFingerInput || touch.type == .pencil else { return }
        capture(touch, event: event)
        let loc = touch.location(in: self)
        onBegan?(loc, normalized(touch.force, max: touch.maximumPossibleForce))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        guard allowsFingerInput || touch.type == .pencil else { return }
        capture(touch, event: event)
        let loc = touch.location(in: self)
        onMoved?(loc, normalized(touch.force, max: touch.maximumPossibleForce))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        state?.isTouching = false
        onEnded?()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        state?.isTouching = false
        onEnded?()
    }

    private func capture(_ touch: UITouch, event: UIEvent?) {
        guard let state else { return }
        let loc = touch.location(in: self)
        let now = touch.timestamp
        let dt = now - lastTimestamp
        let dist = hypot(loc.x - lastLocation.x, loc.y - lastLocation.y)
        let velocity = dt > 0.0001 ? dist / CGFloat(dt) : 0

        state.isTouching = true
        state.force = touch.force
        state.maximumPossibleForce = touch.maximumPossibleForce
        state.altitudeAngle = touch.altitudeAngle
        state.azimuthAngle = touch.azimuthAngle(in: self)
        state.rollAngle = touch.rollAngle
        state.previousLocation = lastLocation
        state.location = loc
        state.velocity = velocity
        state.timestamp = now
        state.touchType = PencilInputState.TouchTypeLabel.from(touch.type)

        if let event {
            state.coalescedTouchCount = event.coalescedTouches(for: touch)?.count ?? 0
            state.predictedTouchCount = event.predictedTouches(for: touch)?.count ?? 0
        }

        lastTimestamp = now
        lastLocation = loc
    }

    private func normalized(_ f: CGFloat, max m: CGFloat) -> CGFloat {
        guard m > 0 else { return 0 }
        return min(max(f / m, 0), 1)
    }

    // MARK: - Hover

    @objc private func handleHover(_ rec: UIHoverGestureRecognizer) {
        guard let state else { return }
        switch rec.state {
        case .began, .changed:
            state.isHovering = true
            state.hoverLocation = rec.location(in: self)
            state.hoverZ = rec.zOffset
            state.hoverAltitudeAngle = rec.altitudeAngle
            state.hoverAzimuthAngle = rec.azimuthAngle(in: self)
            state.hoverRollAngle = rec.rollAngle
        default:
            state.isHovering = false
            state.hoverZ = 0
        }
    }

    // MARK: - UIPencilInteractionDelegate

    func pencilInteraction(_ interaction: UIPencilInteraction,
                           didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        guard let state else { return }
        let phase: PencilInputState.SqueezePhase
        switch squeeze.phase {
        case .began: phase = .began
        case .changed: phase = .changed
        case .ended: phase = .ended
        case .cancelled: phase = .cancelled
        @unknown default: phase = .idle
        }
        state.squeezePhase = phase
        state.lastSqueezeTimestamp = squeeze.timestamp

        if phase == .ended {
            state.squeezeCount += 1
            // 시각화 용도로 0.4초 후 idle 로 복귀
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak state] in
                if state?.squeezePhase == .ended { state?.squeezePhase = .idle }
            }
        }

        if let pose = squeeze.hoverPose {
            state.isHovering = true
            state.hoverLocation = pose.location
            state.hoverZ = pose.zOffset
            state.hoverAltitudeAngle = pose.altitudeAngle
            state.hoverAzimuthAngle = pose.azimuthAngle
            state.hoverRollAngle = pose.rollAngle
        }
        onSqueeze?(phase)
    }

    func pencilInteraction(_ interaction: UIPencilInteraction,
                           didReceiveTap tap: UIPencilInteraction.Tap) {
        state?.doubleTapCount += 1
        if let pose = tap.hoverPose, let state {
            state.isHovering = true
            state.hoverLocation = pose.location
            state.hoverZ = pose.zOffset
            state.hoverAltitudeAngle = pose.altitudeAngle
            state.hoverAzimuthAngle = pose.azimuthAngle
            state.hoverRollAngle = pose.rollAngle
        }
    }
}
