import Foundation
import Metal
import StrandCore

/// Owns one place and the two passes that paint it: sky and land, which change slowly, then the water that answers
/// them. Knows nothing about views. The shaders come ready built (`Tools/build_tarn_shaders.sh`).
final class TarnRenderer: @unchecked Sendable {
    let device: MTLDevice, queue: MTLCommandQueue
    let place: TarnPlace
    private var placeUniforms: TarnPlaceUniforms
    private let land: MTLRenderPipelineState
    private let lake: MTLRenderPipelineState
    private var maps: [MTLTexture] = []
    private let sky: MTLTexture
    private var landPicture: MTLTexture?
    private var air: TarnAir?
    private var airSeen: [Float] = []

    static let format = MTLPixelFormat.bgra8Unorm

    init?(folder: URL, library: URL) {
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("place.json")),
              let place = TarnPlace.decode(data),
              let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let shaders = try? device.makeLibrary(URL: library) else { return nil }
        self.device = device
        self.queue = queue
        self.place = place
        placeUniforms = place.uniforms

        func pipeline(_ fragment: String, _ format: MTLPixelFormat) -> MTLRenderPipelineState? {
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = shaders.makeFunction(name: "vs")
            d.fragmentFunction = shaders.makeFunction(name: fragment)
            d.colorAttachments[0].pixelFormat = format
            return try? device.makeRenderPipelineState(descriptor: d)
        }
        guard let landState = pipeline("land", .rgba16Float), let lakeState = pipeline("lake", Self.format) else { return nil }
        land = landState
        lake = lakeState

        let skyShape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: TarnAir.wide,
                                                                height: TarnAir.high, mipmapped: false)
        skyShape.usage = .shaderRead
        skyShape.storageMode = .shared
        guard let skyTexture = device.makeTexture(descriptor: skyShape) else { return nil }
        sky = skyTexture

        let kinds: [(String, Int, MTLPixelFormat)] = [("form", 8, .rgba16Unorm), ("ground", 4, .rgba8Unorm),
                                                      ("sky1", 4, .rgba8Unorm), ("sky2", 4, .rgba8Unorm),
                                                      ("noise", 4, .rgba8Unorm)]
        for (name, bytes, format) in kinds {
            let width = name == "noise" ? 512 : place.map[0], height = name == "noise" ? 512 : place.map[1]
            guard let packed = try? Data(contentsOf: folder.appendingPathComponent(name + ".bin")),
                  let raw = try? (packed as NSData).decompressed(using: .zlib) as Data,
                  raw.count == width * height * bytes else { return nil }
            let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: width, height: height,
                                                                 mipmapped: name == "noise")
            shape.usage = .shaderRead
            shape.storageMode = .shared
            guard let texture = device.makeTexture(descriptor: shape) else { return nil }
            raw.withUnsafeBytes {
                texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: $0.baseAddress!,
                                bytesPerRow: width * bytes)
            }
            maps.append(texture)
        }
    }

    /// Paints `uniforms` into `target`. `keepLand` leaves sky and shore as they were and draws only the water.
    func encode(_ buffer: MTLCommandBuffer, uniforms: TarnSceneUniforms, to target: MTLTexture, keepLand: Bool) {
        var u = uniforms
        // The light is worked out again only when sun or moon have moved by what an eye could see.
        let now = [u.sunAlt, u.sunDir.x * 4, u.sunDir.y * 4, u.moonAlt / 4, u.moonDir.x, u.moonDir.y, u.moonLit / 10]
        if airSeen.isEmpty || zip(now, airSeen).contains(where: { abs($0 - $1) > 0.0012 }) {
            let fresh = TarnAir(sun: u.sunDir, sunAlt: u.sunAlt, moon: u.moonDir, moonAlt: u.moonAlt, moonLit: u.moonLit,
                                width: place.size[0], horizon: place.horizonY, k: place.tangent)
            let half = fresh.sky.map { Float16($0) }
            half.withUnsafeBytes {
                sky.replace(region: MTLRegionMake2D(0, 0, TarnAir.wide, TarnAir.high), mipmapLevel: 0,
                            withBytes: $0.baseAddress!, bytesPerRow: TarnAir.wide * 8)
            }
            air = fresh
            airSeen = now
        }
        guard let light = air?.light else { return }

        let width = Int(u.size.x * u.scale), height = Int(u.size.y * u.scale)
        var keep = keepLand
        if landPicture?.width != width || landPicture?.height != height {
            let shape = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: width, height: height,
                                                                 mipmapped: false)
            shape.usage = [.renderTarget, .shaderRead]
            shape.storageMode = .private
            landPicture = device.makeTexture(descriptor: shape)
            keep = false
        }
        guard let landPicture else { return }

        func pass(_ into: MTLTexture, _ state: MTLRenderPipelineState, _ textures: [(MTLTexture, Int)]) {
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = into
            d.colorAttachments[0].loadAction = .dontCare
            d.colorAttachments[0].storeAction = .store
            guard let encoder = buffer.makeRenderCommandEncoder(descriptor: d) else { return }
            encoder.setRenderPipelineState(state)
            for (texture, index) in textures { encoder.setFragmentTexture(texture, index: index) }
            encoder.setFragmentBytes(&u, length: MemoryLayout<TarnSceneUniforms>.stride, index: 0)
            encoder.setFragmentBytes(&placeUniforms, length: MemoryLayout<TarnPlaceUniforms>.stride, index: 1)
            light.withUnsafeBytes { encoder.setFragmentBytes($0.baseAddress!, length: $0.count, index: 2) }
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
        if !keep {
            pass(landPicture, land, [(sky, 0), (maps[0], 1), (maps[1], 2), (maps[2], 3), (maps[3], 4), (maps[4], 5)])
        }
        pass(target, lake, [(sky, 0), (maps[0], 1), (maps[1], 2), (maps[4], 5), (landPicture, 6)])
    }
}
