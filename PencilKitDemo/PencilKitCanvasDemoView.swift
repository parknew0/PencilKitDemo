//
//  PencilKitCanvasDemoView.swift
//  PencilKitDemo
//
//  실제 PencilKit 의 PKCanvasView + PKToolPicker 를 사용하는 데모.
//  - PKDrawing 으로 그린 결과 조회 가능
//  - 도구 선택, 줌, 지우개 등 PencilKit 의 기본 기능을 그대로 사용
//

import SwiftUI
import PencilKit

struct PencilKitCanvasDemoView: View {
    @State private var canvas = PKCanvasView()
    @State private var drawing = PKDrawing()
    @State private var rulerEnabled = false
    @State private var allowsFinger = false
    @State private var strokeCount = 0

    var body: some View {
        VStack(spacing: 8) {
            controls
            PKCanvasViewRepresentable(canvasView: $canvas,
                                      drawing: $drawing,
                                      rulerEnabled: $rulerEnabled,
                                      allowsFinger: $allowsFinger,
                                      onChange: { strokeCount = $0.strokes.count })
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
        .padding(12)
        .navigationTitle("PencilKit Canvas")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    canvas.drawing = PKDrawing()
                } label: { Label("Clear", systemImage: "trash") }
            }
        }
    }

    private var controls: some View {
        HStack(spacing: 16) {
            Toggle("자(룰러)", isOn: $rulerEnabled)
            Toggle("손가락 입력 허용", isOn: $allowsFinger)
            Spacer()
            Label("Strokes: \(strokeCount)", systemImage: "scribble")
                .font(.callout.monospaced())
        }
        .padding(.horizontal, 8)
    }
}

struct PKCanvasViewRepresentable: UIViewRepresentable {
    @Binding var canvasView: PKCanvasView
    @Binding var drawing: PKDrawing
    @Binding var rulerEnabled: Bool
    @Binding var allowsFinger: Bool
    var onChange: (PKDrawing) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeUIView(context: Context) -> PKCanvasView {
        canvasView.delegate = context.coordinator
        canvasView.drawingPolicy = allowsFinger ? .anyInput : .pencilOnly
        canvasView.isRulerActive = rulerEnabled
        canvasView.backgroundColor = .black
        canvasView.alwaysBounceVertical = false

        DispatchQueue.main.async {
            let picker = PKToolPicker()
            picker.setVisible(true, forFirstResponder: canvasView)
            picker.addObserver(canvasView)
            canvasView.becomeFirstResponder()
            context.coordinator.toolPicker = picker
        }
        return canvasView
    }

    func updateUIView(_ uiView: PKCanvasView, context: Context) {
        uiView.isRulerActive = rulerEnabled
        uiView.drawingPolicy = allowsFinger ? .anyInput : .pencilOnly
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate {
        let parent: PKCanvasViewRepresentable
        var toolPicker: PKToolPicker?
        init(parent: PKCanvasViewRepresentable) { self.parent = parent }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            parent.drawing = canvasView.drawing
            parent.onChange(canvasView.drawing)
        }
    }
}
