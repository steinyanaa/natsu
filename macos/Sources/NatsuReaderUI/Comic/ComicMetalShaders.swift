import Metal
import NatsuCore
import simd

/// Uniform payload sent to the Metal vertex & fragment shaders for each rendered tile quad.
public struct ComicTileUniforms {
    /// Quad origin (x, y) and size (w, h) in viewport pixels (top-left origin).
    public var quadRect: SIMD4<Float>
    /// Viewport size (width, height) in pixels.
    public var viewportSize: SIMD2<Float>
    /// Texture dimensions (width, height) in texels for Lanczos-3 resampling.
    public var textureSize: SIMD2<Float>
    /// Night filter mode: 0 = off, 1 = sepia, 2 = dim, 3 = invert.
    public var nightFilterMode: UInt32
    /// Sampling mode: 0 = hardware bilinear, 1 = crisp Lanczos-3.
    public var samplingMode: UInt32
    /// Padding to maintain 16-byte Metal buffer alignment.
    public var _pad0: UInt32 = 0
    public var _pad1: UInt32 = 0

    public init(
        quadRect: SIMD4<Float>,
        viewportSize: SIMD2<Float>,
        textureSize: SIMD2<Float>,
        nightFilter: ComicNightFilter,
        useLanczos: Bool
    ) {
        self.quadRect = quadRect
        self.viewportSize = viewportSize
        self.textureSize = textureSize
        switch nightFilter {
        case .off: self.nightFilterMode = 0
        case .sepia: self.nightFilterMode = 1
        case .dim: self.nightFilterMode = 2
        case .invert: self.nightFilterMode = 3
        }
        self.samplingMode = useLanczos ? 1 : 0
    }
}

/// Embedded Metal Shading Language (MSL) source for the tiled manga/comic renderer.
/// Compiled via `MTLDevice.makeLibrary(source:options:)` so SwiftPM targets work
/// identically with or without an Xcode `.metallib` build phase.
public enum ComicMetalShaders {
    public static let source: String = """
    #include <metal_stdlib>
    using namespace metal;

    struct ComicTileUniforms {
        float4 quadRect;      // (x, y, width, height) in viewport pixels, top-left origin
        float2 viewportSize;  // (width, height) in viewport pixels
        float2 textureSize;   // (width, height) in texels
        uint nightFilterMode; // 0 = off, 1 = sepia, 2 = dim, 3 = invert
        uint samplingMode;    // 0 = bilinear, 1 = lanczos3
        uint _pad0;
        uint _pad1;
    };

    struct VertexOut {
        float4 position [[position]];
        float2 texCoord;
    };

    // Full-quad triangle strip generated from vertex_id [0..3].
    vertex VertexOut comicTileVertex(
        uint vid [[vertex_id]],
        constant ComicTileUniforms &u [[buffer(0)]]
    ) {
        constexpr float2 corners[4] = {
            float2(0.0, 0.0),
            float2(1.0, 0.0),
            float2(0.0, 1.0),
            float2(1.0, 1.0)
        };

        float2 unit = corners[vid];
        float2 pixelPos = u.quadRect.xy + unit * u.quadRect.zw;

        // Convert top-left pixel coordinates to Metal NDC [-1, 1] (Y-up).
        float ndcX = (pixelPos.x / max(1.0f, u.viewportSize.x)) * 2.0f - 1.0f;
        float ndcY = 1.0f - (pixelPos.y / max(1.0f, u.viewportSize.y)) * 2.0f;

        VertexOut out;
        out.position = float4(ndcX, ndcY, 0.0f, 1.0f);
        out.texCoord = unit;
        return out;
    }

    static inline float lanczosWeight(float x) {
        float ax = abs(x);
        if (ax < 1e-5f) {
            return 1.0f;
        }
        if (ax >= 3.0f) {
            return 0.0f;
        }
        float pix = 3.14159265358979323846f * ax;
        float pix3 = pix / 3.0f;
        return (sin(pix) / pix) * (sin(pix3) / pix3);
    }

    static inline float4 sampleLanczos3(
        texture2d<float> tex,
        sampler s,
        float2 uv,
        float2 texSize
    ) {
        float2 invSize = 1.0f / max(float2(1.0f), texSize);
        float2 texelPos = uv * texSize - 0.5f;
        float2 base = floor(texelPos);
        float2 frac = texelPos - base;

        float4 accum = float4(0.0f);
        float weightSum = 0.0f;

        for (int j = -2; j <= 3; ++j) {
            float wy = lanczosWeight(float(j) - frac.y);
            float sampleY = clamp((base.y + float(j) + 0.5f) * invSize.y, 0.0f, 1.0f);
            for (int i = -2; i <= 3; ++i) {
                float wx = lanczosWeight(float(i) - frac.x);
                float w = wx * wy;
                float sampleX = clamp((base.x + float(i) + 0.5f) * invSize.x, 0.0f, 1.0f);
                accum += tex.sample(s, float2(sampleX, sampleY)) * w;
                weightSum += w;
            }
        }

        return weightSum > 1e-5f ? clamp(accum / weightSum, 0.0f, 1.0f) : tex.sample(s, uv);
    }

    // Single-pass GPU night-mode tone mapping matching src/styles/reader.css:L1531-L1545.
    static inline float3 applyNightFilter(float3 rgb, uint mode) {
        if (mode == 1u) {
            // sepia(0.4) brightness(0.88) contrast(0.96)
            float3 sepiaColor = float3(
                dot(rgb, float3(0.393f, 0.769f, 0.189f)),
                dot(rgb, float3(0.349f, 0.686f, 0.168f)),
                dot(rgb, float3(0.272f, 0.534f, 0.131f))
            );
            float3 mixed = mix(rgb, sepiaColor, 0.40f);
            mixed *= 0.88f;
            mixed = (mixed - 0.5f) * 0.96f + 0.5f;
            return clamp(mixed, 0.0f, 1.0f);
        }

        if (mode == 2u) {
            // dim: brightness(0.72) contrast(0.94)
            float3 dimmed = rgb * 0.72f;
            dimmed = (dimmed - 0.5f) * 0.94f + 0.5f;
            return clamp(dimmed, 0.0f, 1.0f);
        }

        if (mode == 3u) {
            // invert(1) hue-rotate(180deg) brightness(0.95)
            // Exact W3C Filter Effects 1.0 hue-rotate(180deg) matrix preserves colored artwork
            // while flipping white backgrounds to dark.
            float3 inv = 1.0f - rgb;
            float3 rotated = float3(
                dot(inv, float3(-0.574f,  1.430f,  0.144f)),
                dot(inv, float3( 0.426f,  0.430f,  0.144f)),
                dot(inv, float3( 0.426f,  1.430f, -0.856f))
            );
            return clamp(rotated * 0.95f, 0.0f, 1.0f);
        }

        return rgb;
    }

    fragment float4 comicTileFragment(
        VertexOut in [[stage_in]],
        texture2d<float> pageTexture [[texture(0)]],
        sampler linearSampler [[sampler(0)]],
        constant ComicTileUniforms &u [[buffer(0)]]
    ) {
        float4 color = (u.samplingMode == 1u)
            ? sampleLanczos3(pageTexture, linearSampler, in.texCoord, u.textureSize)
            : pageTexture.sample(linearSampler, in.texCoord);

        color.rgb = applyNightFilter(color.rgb, u.nightFilterMode);
        return color;
    }
    """

    /// Builds the Metal render pipeline state for tiled comic page rendering.
    public static func makePipelineState(
        device: MTLDevice,
        pixelFormat: MTLPixelFormat
    ) throws -> MTLRenderPipelineState {
        let library = try device.makeLibrary(source: source, options: nil)
        guard let vertexFn = library.makeFunction(name: "comicTileVertex"),
              let fragmentFn = library.makeFunction(name: "comicTileFragment") else {
            throw NSError(
                domain: "NatsuReaderUI.ComicMetalShaders",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Failed to locate comicTileVertex/comicTileFragment."]
            )
        }

        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "Natsu.ComicTilePipeline"
        descriptor.vertexFunction = vertexFn
        descriptor.fragmentFunction = fragmentFn
        descriptor.colorAttachments[0].pixelFormat = pixelFormat
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].rgbBlendOperation = .add
        descriptor.colorAttachments[0].alphaBlendOperation = .add
        descriptor.colorAttachments[0].sourceRGBBlendFactor = .sourceAlpha
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        descriptor.colorAttachments[0].sourceAlphaBlendFactor = .one
        descriptor.colorAttachments[0].destinationAlphaBlendFactor = .oneMinusSourceAlpha

        return try device.makeRenderPipelineState(descriptor: descriptor)
    }
}
