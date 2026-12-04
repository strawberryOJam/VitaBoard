import Metal
import simd

public struct BubbleMeshVertex {
    public var position: SIMD3<Float>
    public var normal: SIMD3<Float>
    public var uv: SIMD2<Float>
    public var partID: Float // 0 = front convex dome, 1 = glass rim, 2 = back convex dome

    public init(position: SIMD3<Float>, normal: SIMD3<Float>, uv: SIMD2<Float>, partID: Float) {
        self.position = position
        self.normal = normal
        self.uv = uv
        self.partID = partID
    }
}

/// Procedurally builds a true 3D beveled lenticular glass coin / PS Vita bubble mesh:
/// - Front convex spherical dome (`partID = 0`)
/// - Rounded extruded glass rim edge (`partID = 1`)
/// - Back convex spherical dome (`partID = 2`)
public final class BubbleMesh {
    public let vertexBuffer: MTLBuffer
    public let indexBuffer: MTLBuffer
    public let indexCount: Int

    public static func vertexDescriptor() -> MTLVertexDescriptor {
        let desc = MTLVertexDescriptor()
        // position: float3
        desc.attributes[0].format = .float3
        desc.attributes[0].offset = MemoryLayout<BubbleMeshVertex>.offset(of: \.position) ?? 0
        desc.attributes[0].bufferIndex = 0
        // normal: float3
        desc.attributes[1].format = .float3
        desc.attributes[1].offset = MemoryLayout<BubbleMeshVertex>.offset(of: \.normal) ?? 16
        desc.attributes[1].bufferIndex = 0
        // uv: float2
        desc.attributes[2].format = .float2
        desc.attributes[2].offset = MemoryLayout<BubbleMeshVertex>.offset(of: \.uv) ?? 32
        desc.attributes[2].bufferIndex = 0
        // partID: float
        desc.attributes[3].format = .float
        desc.attributes[3].offset = MemoryLayout<BubbleMeshVertex>.offset(of: \.partID) ?? 40
        desc.attributes[3].bufferIndex = 0

        desc.layouts[0].stride = MemoryLayout<BubbleMeshVertex>.stride
        desc.layouts[0].stepRate = 1
        desc.layouts[0].stepFunction = .perVertex
        return desc
    }

    public init?(device: MTLDevice, segments: Int = 64, domeRings: Int = 12, rimSteps: Int = 6) {
        var vertices: [BubbleMeshVertex] = []
        var indices: [UInt32] = []

        // Base 3D proportions at default coinThickness = 0.15
        let edgeHalfThick: Float = 0.068
        let domeHeight: Float = 0.155
        let bevelInset: Float = 0.028

        // Helper for front/back convex dome spherical cap height & outward normal
        func domePoint(r: Float, signZ: Float) -> (z: Float, nr: Float, nz: Float) {
            let clampedR: Float = min(max(r, 0), 1)
            let capR: Float = 1.0 - bevelInset
            let t: Float = min(1.0, clampedR / capR)
            let baseRoot: Float = sqrt(Float(0.22))
            let innerTerm: Float = max(Float(0.001), Float(1.0) - t * t * Float(0.78))
            let innerRoot: Float = sqrt(innerTerm)
            let domeProfile: Float = innerRoot - baseRoot
            let normScale: Float = Float(1.0) / (Float(1.0) - baseRoot)
            let scaledHeight: Float = domeHeight * domeProfile * normScale
            let z: Float = signZ * (edgeHalfThick + scaledHeight)

            // Analytical slope dz/dr
            let denom: Float = max(Float(0.08), innerRoot)
            let dzdt: Float = -(domeHeight * normScale * Float(0.78) * t) / denom
            let dzdr: Float = dzdt / capR
            let n = simd_normalize(SIMD2<Float>(-dzdr, signZ))
            return (z, n.x, n.y)
        }

        // 1. FRONT CONVEX DOME (partID = 0)
        let frontCenterIdx = UInt32(vertices.count)
        let fc = domePoint(r: 0, signZ: 1.0)
        vertices.append(BubbleMeshVertex(
            position: SIMD3<Float>(0, 0, fc.z),
            normal: SIMD3<Float>(0, 0, 1),
            uv: SIMD2<Float>(0.5, 0.5),
            partID: 0.0
        ))

        let frontCapRadius: Float = 1.0 - bevelInset
        let frontRingStart = UInt32(vertices.count)
        for ring in 1...domeRings {
            let frac = Float(ring) / Float(domeRings)
            let r = frontCapRadius * frac
            let dp = domePoint(r: r, signZ: 1.0)
            for s in 0..<segments {
                let theta = (Float(s) / Float(segments)) * Float.pi * 2.0
                let ca = cos(theta)
                let sa = sin(theta)
                let x = r * ca
                let y = r * sa
                let n = simd_normalize(SIMD3<Float>(dp.nr * ca, dp.nr * sa, dp.nz))
                vertices.append(BubbleMeshVertex(
                    position: SIMD3<Float>(x, y, dp.z),
                    normal: n,
                    uv: SIMD2<Float>(0.5 + x * 0.5, 0.5 - y * 0.5),
                    partID: 0.0
                ))
            }
        }

        // Center fan for front dome
        for s in 0..<segments {
            let nextS = (s + 1) % segments
            indices.append(frontCenterIdx)
            indices.append(frontRingStart + UInt32(s))
            indices.append(frontRingStart + UInt32(nextS))
        }
        // Concentric rings for front dome
        for ring in 0..<(domeRings - 1) {
            let r0 = frontRingStart + UInt32(ring * segments)
            let r1 = frontRingStart + UInt32((ring + 1) * segments)
            for s in 0..<segments {
                let nextS = (s + 1) % segments
                indices.append(r0 + UInt32(s))
                indices.append(r1 + UInt32(s))
                indices.append(r1 + UInt32(nextS))

                indices.append(r0 + UInt32(s))
                indices.append(r1 + UInt32(nextS))
                indices.append(r0 + UInt32(nextS))
            }
        }

        // 2. EXTRUDED ROUNDED GLASS RIM / BEVEL (partID = 1)
        let rimStart = UInt32(vertices.count)
        for step in 0...rimSteps {
            let u = Float(step) / Float(rimSteps) // 0 = front bevel join, 1 = back bevel join
            let phi = (0.5 - u) * Float.pi        // +pi/2 -> -pi/2
            let r = frontCapRadius + bevelInset * cos(phi)
            let z = edgeHalfThick * sin(phi)
            let nr = cos(phi)
            let nz = sin(phi)

            for s in 0..<segments {
                let theta = (Float(s) / Float(segments)) * Float.pi * 2.0
                let ca = cos(theta)
                let sa = sin(theta)
                let x = r * ca
                let y = r * sa
                let n = simd_normalize(SIMD3<Float>(nr * ca, nr * sa, nz))
                vertices.append(BubbleMeshVertex(
                    position: SIMD3<Float>(x, y, z),
                    normal: n,
                    uv: SIMD2<Float>(0.5 + x * 0.5, 0.5 - y * 0.5),
                    partID: 1.0
                ))
            }
        }

        for step in 0..<rimSteps {
            let r0 = rimStart + UInt32(step * segments)
            let r1 = rimStart + UInt32((step + 1) * segments)
            for s in 0..<segments {
                let nextS = (s + 1) % segments
                indices.append(r0 + UInt32(s))
                indices.append(r1 + UInt32(s))
                indices.append(r1 + UInt32(nextS))

                indices.append(r0 + UInt32(s))
                indices.append(r1 + UInt32(nextS))
                indices.append(r0 + UInt32(nextS))
            }
        }

        // 3. BACK CONVEX FROSTED DOME (partID = 2)
        let backCenterIdx = UInt32(vertices.count)
        let bc = domePoint(r: 0, signZ: -1.0)
        vertices.append(BubbleMeshVertex(
            position: SIMD3<Float>(0, 0, bc.z),
            normal: SIMD3<Float>(0, 0, -1),
            uv: SIMD2<Float>(0.5, 0.5),
            partID: 2.0
        ))

        let backRingStart = UInt32(vertices.count)
        for ring in 1...domeRings {
            let frac = Float(ring) / Float(domeRings)
            let r = frontCapRadius * frac
            let dp = domePoint(r: r, signZ: -1.0)
            for s in 0..<segments {
                let theta = (Float(s) / Float(segments)) * Float.pi * 2.0
                let ca = cos(theta)
                let sa = sin(theta)
                let x = r * ca
                let y = r * sa
                let n = simd_normalize(SIMD3<Float>(dp.nr * ca, dp.nr * sa, dp.nz))
                vertices.append(BubbleMeshVertex(
                    position: SIMD3<Float>(x, y, dp.z),
                    normal: n,
                    uv: SIMD2<Float>(0.5 + x * 0.5, 0.5 - y * 0.5),
                    partID: 2.0
                ))
            }
        }

        // Reverse winding on back dome so outward face normals face away from center
        for s in 0..<segments {
            let nextS = (s + 1) % segments
            indices.append(backCenterIdx)
            indices.append(backRingStart + UInt32(nextS))
            indices.append(backRingStart + UInt32(s))
        }
        for ring in 0..<(domeRings - 1) {
            let r0 = backRingStart + UInt32(ring * segments)
            let r1 = backRingStart + UInt32((ring + 1) * segments)
            for s in 0..<segments {
                let nextS = (s + 1) % segments
                indices.append(r0 + UInt32(s))
                indices.append(r1 + UInt32(nextS))
                indices.append(r1 + UInt32(s))

                indices.append(r0 + UInt32(s))
                indices.append(r0 + UInt32(nextS))
                indices.append(r1 + UInt32(nextS))
            }
        }

        guard let vb = device.makeBuffer(
            bytes: vertices,
            length: MemoryLayout<BubbleMeshVertex>.stride * vertices.count,
            options: .storageModeShared
        ),
        let ib = device.makeBuffer(
            bytes: indices,
            length: MemoryLayout<UInt32>.stride * indices.count,
            options: .storageModeShared
        ) else {
            return nil
        }

        self.vertexBuffer = vb
        self.indexBuffer = ib
        self.indexCount = indices.count
    }
}
