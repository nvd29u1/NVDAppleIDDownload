// SiriMetalView.swift — iOS 27 Siri animation (Wave + Fluid Dots), rendered with Metal.
// Source: WillSuo-Github/Siri27SiriAnimation (MIT, Copyright (c) 2026 Will Suo)
// https://github.com/WillSuo-Github/Siri27SiriAnimation
// Copied into NVDAppleIDDownload 3.0 build 4 with two small adaptations:
//   1. SiriRenderer init is failable instead of fatalError — if Metal is
//      unavailable the view falls back to a static gradient, never a crash.
//   2. The animation pauses when Reduce Motion is on.
// The shaders (SiriShaders.metal, same folder) only draw; no network,
// permissions, or data access. iOS-only: on macOS this file compiles to nothing.

#if os(iOS)
import MetalKit
import SwiftUI

enum SiriAnimationMode: String, CaseIterable, Identifiable {
    case wave
    case fluidDots

    var id: Self { self }

    var title: String {
        switch self {
        case .wave:
            "Wave"
        case .fluidDots:
            "Fluid Dots"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .wave:
            "Siri wave animation"
        case .fluidDots:
            "Siri fluid dots animation"
        }
    }
}

struct SiriMetalView: UIViewRepresentable {
    var mode: SiriAnimationMode

    func makeCoordinator() -> SiriRenderer? {
        SiriRenderer(mode: mode)
    }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator?.device)
        view.delegate = context.coordinator
        view.colorPixelFormat = .bgra8Unorm
        view.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        view.framebufferOnly = true
        view.enableSetNeedsDisplay = false
        view.isPaused = UIAccessibility.isReduceMotionEnabled
        view.preferredFramesPerSecond = 60
        view.autoResizeDrawable = true
        return view
    }

    func updateUIView(_ uiView: MTKView, context: Context) {
        context.coordinator?.mode = mode
        uiView.isPaused = UIAccessibility.isReduceMotionEnabled
    }
}

private struct SiriShaderUniforms {
    var iResolution: SIMD2<Float>
    var iTime: Float
    var padding: Float = 0
}

final class SiriRenderer: NSObject, MTKViewDelegate {
    let device: MTLDevice

    var mode: SiriAnimationMode

    private let commandQueue: MTLCommandQueue
    private let wavePipeline: MTLRenderPipelineState
    private let fluidDotsPipeline: MTLRenderPipelineState
    private let startTime = CACurrentMediaTime()

    init?(mode: SiriAnimationMode) {
        guard let device = MTLCreateSystemDefaultDevice(),
              let commandQueue = device.makeCommandQueue(),
              let library = try? device.makeDefaultLibrary(bundle: .main),
              let wavePipeline = Self.makePipeline(
                device: device,
                library: library,
                fragmentName: "siriWaveFragment"
              ),
              let fluidDotsPipeline = Self.makePipeline(
                device: device,
                library: library,
                fragmentName: "siriFluidDotsFragment"
              )
        else {
            return nil
        }

        self.device = device
        self.mode = mode
        self.commandQueue = commandQueue
        self.wavePipeline = wavePipeline
        self.fluidDotsPipeline = fluidDotsPipeline

        super.init()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        guard
            let drawable = view.currentDrawable,
            let renderPassDescriptor = view.currentRenderPassDescriptor,
            let commandBuffer = commandQueue.makeCommandBuffer(),
            let commandEncoder = commandBuffer.makeRenderCommandEncoder(descriptor: renderPassDescriptor)
        else {
            return
        }

        var uniforms = SiriShaderUniforms(
            iResolution: SIMD2(Float(view.drawableSize.width), Float(view.drawableSize.height)),
            iTime: Float(CACurrentMediaTime() - startTime)
        )

        commandEncoder.setRenderPipelineState(pipeline(for: mode))
        commandEncoder.setFragmentBytes(
            &uniforms,
            length: MemoryLayout<SiriShaderUniforms>.stride,
            index: 0
        )
        commandEncoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        commandEncoder.endEncoding()

        commandBuffer.present(drawable)
        commandBuffer.commit()
    }

    private func pipeline(for mode: SiriAnimationMode) -> MTLRenderPipelineState {
        switch mode {
        case .wave:
            wavePipeline
        case .fluidDots:
            fluidDotsPipeline
        }
    }

    private static func makePipeline(
        device: MTLDevice,
        library: MTLLibrary,
        fragmentName: String
    ) -> MTLRenderPipelineState? {
        guard
            let vertexFunction = library.makeFunction(name: "siriFullscreenVertex"),
            let fragmentFunction = library.makeFunction(name: fragmentName)
        else {
            return nil
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = vertexFunction
        descriptor.fragmentFunction = fragmentFunction
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm

        do {
            return try device.makeRenderPipelineState(descriptor: descriptor)
        } catch {
            return nil
        }
    }
}

/// Banner hiệu ứng Siri dùng ở mục Giới thiệu (Cài đặt chính).
/// Chế độ Wave mặc định, trang nhã; nếu Metal không có thì hiện dải
/// màu tĩnh thay cho animation, không bao giờ văng app.
struct SiriWaveBanner: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.25, blue: 0.55),
                    Color(red: 0.45, green: 0.20, blue: 0.60),
                    Color(red: 0.85, green: 0.30, blue: 0.45),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
            SiriMetalView(mode: .wave)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 110)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityLabel("Siri wave animation")
    }
}
#endif
