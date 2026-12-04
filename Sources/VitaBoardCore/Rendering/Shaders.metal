#include <metal_stdlib>
using namespace metal;

// MARK: - Shared Uniform Structs (16-byte cleanly packed, 1:1 with Swift)

struct WaveUniforms {
    float2 viewportSize;
    float time;
    float scrollOffset;
    float bgAlpha;
    float hueShiftRad;
    float saturation;
    float brightness;
    float waveSpeed;
    float waveAmplitude;
    float waveGlow;
    float scrollParallax;
    float2 gyroOffset;
    float motesIntensity;
    float gyroStrength;
    float4 topColor;
    float4 midColor;
    float4 glowColor;
    float4 bottomColor;
    float4 ribbonTint;
};

struct ShadowUniforms {
    float2 viewportSize;
    float2 centerPx;
    float radiusPx;
    float opacity;
    float softness;
    float _pad0;
};

struct BubbleVertex {
    float3 position [[attribute(0)]];
    float3 normal   [[attribute(1)]];
    float2 uv       [[attribute(2)]];
    float  partID   [[attribute(3)]]; // 0 = front dome, 1 = glass rim, 2 = back dome
};

struct BubbleUniforms {
    float2 viewportSize;
    float2 centerPx;
    float2 squashXY;
    float2 gyroOffset;
    float radiusPx;
    float scale;
    float alpha;
    float hoverGlow;
    float rotX;
    float rotY;
    float rotZ;
    float gyroStrength;
    float coinThickness;
    float lensRefraction;
    float specularIntensity;
    float specularSize;
    float rimFresnelGlow;
    float bottomBounceGlow;
    float backFrostOpacity;
    float iconCropZoom;
    float iconVibrancy;
    float zSliceBase;
    float zSliceWidth;
    float isEchoShell;
};

struct QuadUniforms {
    float2 viewportSize;
    float4 rectPx;       // x, y (top-left), w, h
    float alpha;
    float param0;        // activeWeight for dots / progress for ripples
    float param1;        // intensity for ripples
    float param2;
};

// MARK: - Color & Noise Helpers

static float3 applyHueSatBright(float3 col, float hueRad, float sat, float bright) {
    const float3 k = float3(0.57735027);
    float cosA = cos(hueRad);
    float sinA = sin(hueRad);
    float3 rotated = col * cosA + cross(k, col) * sinA + k * dot(k, col) * (1.0 - cosA);

    float luma = dot(rotated, float3(0.2126, 0.7152, 0.0722));
    float3 saturated = mix(float3(luma), rotated, sat);
    return clamp(saturated * bright, 0.0, 1.0);
}

static float hash12(float2 p) {
    float3 p3 = fract(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

static float2 hash22(float2 p) {
    float3 p3 = fract(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

// MARK: - 1. Sony PS Vita LiveArea Silk Wave Background + Drifting Bokeh Light Motes

struct FullscreenOut {
    float4 position [[position]];
    float2 uv; // (0,0) = bottom-left, (1,1) = top-right
};

vertex FullscreenOut waveVertex(uint vid [[vertex_id]]) {
    const float2 pos[3] = {
        float2(-1.0, -1.0),
        float2( 3.0, -1.0),
        float2(-1.0,  3.0)
    };
    FullscreenOut out;
    out.position = float4(pos[vid], 0.999, 1.0);
    out.uv = pos[vid] * 0.5 + 0.5;
    return out;
}

static float2 evaluateSilkRibbon(
    float x,
    float y,
    float t,
    float baseHeight,
    float freqA,
    float freqB,
    float speedA,
    float speedB,
    float amp,
    float drapeFalloff,
    float phaseOffset
) {
    float h = baseHeight
        + sin(x * freqA + t * speedA + phaseOffset) * (0.048 * amp)
        + sin(x * freqB - t * speedB + phaseOffset * 1.7) * (0.026 * amp)
        + cos((x * (freqA * 0.55) + t * (speedA * 0.6)) + phaseOffset * 0.6) * (0.018 * amp);

    float dBelow = h - y;
    float foldMod = 0.74 + 0.26 * sin(x * (freqA * 1.35) + dBelow * 5.2 + t * (speedA * 0.85) + phaseOffset);
    float body = smoothstep(-0.025, 0.012, dBelow) * exp(-max(0.0, dBelow) * drapeFalloff) * foldMod;
    float upperMist = exp(-max(0.0, -dBelow) * 14.5) * smoothstep(0.18, -0.01, -dBelow) * 0.26;
    float edgeLine = exp(-abs(dBelow) * 140.0) * (0.65 + 0.35 * sin(x * 3.2 + t * 0.5 + phaseOffset));

    return float2(body + upperMist, edgeLine);
}

// Delicate floating PS Vita LiveArea bokeh sparkle motes drifting lazily through the wave mist
static float evaluateFloatingMotes(float2 uv, float aspect, float t, float scrollOffset, float2 gyro) {
    float accum = 0.0;

    // Two parallax depth layers of tiny soft-focus luminous bokeh specks
    for (int layer = 0; layer < 2; layer++) {
        float depth = (layer == 0) ? 1.0 : 1.65;
        float gridScale = (layer == 0) ? 6.5 : 10.5;
        float2 p = float2(uv.x * aspect, uv.y) * gridScale;
        p.x += sin(t * 0.14 + float(layer) * 2.1) * 0.35 + gyro.x * 0.16 * depth;
        p.y -= t * (0.14 / depth) + scrollOffset * (0.45 * depth) - gyro.y * 0.12 * depth;

        float2 cell = floor(p);
        float2 f = fract(p) - 0.5;

        float2 rnd = hash22(cell + float2(float(layer) * 37.0, 19.0));
        // Sparse & tasteful: only ~38% of cells carry a gentle glowing speck
        if (rnd.x > 0.62) {
            float2 jitter = (rnd - 0.5) * 0.62;
            jitter.x += sin(t * (0.5 + rnd.y) + rnd.x * 20.0) * 0.08;
            jitter.y += cos(t * (0.4 + rnd.x) + rnd.y * 20.0) * 0.08;

            float d = length(f - jitter);
            float radius = mix(0.032, 0.095, rnd.y) * (layer == 0 ? 1.15 : 0.78);
            float twinkle = 0.55 + 0.45 * sin(t * (1.2 + rnd.x * 2.4) + rnd.y * 31.4);

            // Soft bokeh disc + outer airy halo
            float bokeh = smoothstep(radius, radius * 0.25, d) * 0.55 + exp(-pow(d / max(0.015, radius * 1.4), 2.0)) * 0.45;
            accum += bokeh * twinkle * (layer == 0 ? 0.20 : 0.12);
        }
    }

    // Concentrate motes gracefully across the lower-mid luminous wave zone
    float verticalMask = smoothstep(0.02, 0.25, uv.y) * smoothstep(0.95, 0.32, uv.y);
    return accum * verticalMask;
}

fragment float4 waveFragment(
    FullscreenOut in [[stage_in]],
    constant WaveUniforms &u [[buffer(0)]]
) {
    if (u.bgAlpha <= 0.001) {
        return float4(0.0);
    }

    float2 uv = in.uv;
    float t = u.time * u.waveSpeed;

    // Combined scroll + subtle virtual-gyroscope parallax makes the silk wave breathe with cursor motion!
    float gyroX = u.gyroOffset.x * 0.032 * u.gyroStrength;
    float gyroY = u.gyroOffset.y * 0.024 * u.gyroStrength;
    float parallax = clamp(u.scrollOffset * 0.032 * u.scrollParallax, -0.20, 0.20);
    float y = uv.y + parallax - gyroY;
    float x = uv.x + gyroX;

    // 1. Rich Sony LiveArea multi-stop sky-to-ocean vertical gradient
    float3 baseCol;
    if (y > 0.44) {
        float k = smoothstep(0.44, 0.98, y);
        baseCol = mix(u.midColor.rgb, u.topColor.rgb, pow(k, 0.85));
    } else if (y > 0.22) {
        float k = smoothstep(0.22, 0.44, y);
        baseCol = mix(u.glowColor.rgb * 0.86, u.midColor.rgb, pow(k, 1.05));
    } else {
        float k = smoothstep(0.0, 0.22, y);
        baseCol = mix(u.bottomColor.rgb, u.glowColor.rgb * 0.86, pow(k, 0.92));
    }

    // Broad luminous horizon atmospheric band (shifts softly with virtual gyro!)
    float horizonCenter = 0.30 + 0.032 * sin(x * 2.2 - t * 0.18);
    float horizonBand = exp(-pow((y - horizonCenter) / 0.155, 2.0));
    float bloomCenterX = 0.26 - u.gyroOffset.x * 0.08 * u.gyroStrength;
    float sideBloom = 0.84 + 0.30 * exp(-pow((uv.x - bloomCenterX) / 0.44, 2.0));
    baseCol = mix(baseCol, u.glowColor.rgb, horizonBand * 0.68 * sideBloom * u.waveGlow);

    // 2. Four intersecting Sony silk ribbon sheets sweeping across the lower-mid field
    float amp = u.waveAmplitude;
    float2 r1 = evaluateSilkRibbon(x, y, t, 0.435, 3.1, 5.4, 0.26, 0.17, amp, 5.4, 0.4);
    float2 r2 = evaluateSilkRibbon(x, y, t, 0.370, 2.5, 4.7, -0.21, 0.14, amp * 1.12, 4.6, 2.1);
    float2 r3 = evaluateSilkRibbon(x, y, t, 0.305, 3.8, 6.2, 0.19, -0.15, amp * 0.94, 6.1, 4.2);
    float2 r4 = evaluateSilkRibbon(x, y, t, 0.245, 2.1, 3.9, -0.16, 0.12, amp * 0.85, 7.0, 5.5);

    float ribbonBody = r1.x * 0.32 + r2.x * 0.36 + r3.x * 0.26 + r4.x * 0.18;
    float ribbonEdges = r1.y * 0.24 + r2.y * 0.26 + r3.y * 0.19 + r4.y * 0.13;

    float3 col = baseCol;
    float veilFactor = clamp(ribbonBody * 0.64 * u.waveGlow, 0.0, 0.78);
    col = mix(col, u.ribbonTint.rgb, veilFactor);
    col += u.ribbonTint.rgb * (ribbonEdges * 0.45 * u.waveGlow);

    // 3. Delicate floating PS Vita bokeh light motes drifting inside the silk wave
    if (u.motesIntensity > 0.01) {
        float aspect = u.viewportSize.x / max(1.0, u.viewportSize.y);
        float motes = evaluateFloatingMotes(uv, aspect, t, u.scrollOffset * u.scrollParallax, u.gyroOffset * u.gyroStrength);
        col += u.ribbonTint.rgb * (motes * u.motesIntensity);
    }

    // Subtle deep-corner vignetting
    float2 cornerD = float2((uv.x - 0.5) * 1.15, max(0.0, uv.y - 0.48) * 1.55);
    float vig = 1.0 - clamp(dot(cornerD, cornerD) * 0.30, 0.0, 0.32);
    col *= vig;

    col = applyHueSatBright(col, u.hueShiftRad, u.saturation, u.brightness);

    float dither = (hash12(in.position.xy) - 0.5) / 255.0;
    col = clamp(col + dither, 0.0, 1.0);

    return float4(col * u.bgAlpha, u.bgAlpha);
}

// MARK: - 2. Grounded Soft Drop Shadow Pass

struct ShadowOut {
    float4 position [[position]];
    float2 localPos;
};

vertex ShadowOut shadowVertex(
    uint vid [[vertex_id]],
    constant ShadowUniforms &u [[buffer(0)]]
) {
    const float2 corners[4] = {
        float2(-1.0, -1.0),
        float2( 1.0, -1.0),
        float2(-1.0,  1.0),
        float2( 1.0,  1.0)
    };
    float2 c = corners[vid];
    float quadR = u.radiusPx * 2.25;
    float2 px = u.centerPx + c * quadR;
    float2 ndc = float2(
        (px.x / u.viewportSize.x) * 2.0 - 1.0,
        1.0 - (px.y / u.viewportSize.y) * 2.0
    );

    ShadowOut out;
    out.position = float4(ndc, 0.985, 1.0);
    out.localPos = c * 2.25;
    return out;
}

fragment float4 shadowFragment(
    ShadowOut in [[stage_in]],
    constant ShadowUniforms &u [[buffer(0)]]
) {
    float r = length(in.localPos);
    if (r > 2.20 || u.opacity <= 0.001) {
        discard_fragment();
    }
    float spread = max(0.35, u.softness);
    float core = exp(-pow(r / (0.64 * spread), 2.35));
    float penumbra = exp(-pow(r / (0.94 * spread), 2.05)) * 0.38;
    float window = smoothstep(2.15, 1.15, r);
    float a = clamp((core * 0.76 + penumbra) * window * u.opacity, 0.0, 0.90);
    float3 shadowCol = float3(0.01, 0.025, 0.06);
    return float4(shadowCol * a, a);
}

// MARK: - 3. True 3D Beveled Lenticular Glass Bubble Mesh Pass (with Jelly Squash & Virtual-Gyro Shimmer!)

struct BubbleOut {
    float4 position [[position]];
    float3 worldNormal;
    float3 localPos;
    float2 uv;
    float  partID;
    float3 viewDir;
};

static float3x3 rotationXYZ(float rx, float ry, float rz) {
    float cx = cos(rx), sx = sin(rx);
    float cy = cos(ry), sy = sin(ry);
    float cz = cos(rz), sz = sin(rz);

    float3x3 mx = float3x3(
        float3(1, 0, 0),
        float3(0, cx, sx),
        float3(0, -sx, cx)
    );
    float3x3 my = float3x3(
        float3(cy, 0, -sy),
        float3(0, 1, 0),
        float3(sy, 0, cy)
    );
    float3x3 mz = float3x3(
        float3(cz, sz, 0),
        float3(-sz, cz, 0),
        float3(0, 0, 1)
    );
    return mz * my * mx;
}

vertex BubbleOut bubbleVertex(
    BubbleVertex in [[stage_in]],
    constant BubbleUniforms &u [[buffer(1)]]
) {
    // Apply elastic volume-preserving soap-bubble squash & stretch + dynamic 3D coin thickness!
    float thicknessMul = max(0.25, u.coinThickness / 0.15);
    float3 scaleVec = float3(u.squashXY.x, u.squashXY.y, thicknessMul);
    float3 localP = in.position * scaleVec;
    float3 localN = normalize(in.normal / scaleVec);

    float3x3 rot = rotationXYZ(u.rotX, u.rotY, u.rotZ);
    float3 rotP = rot * localP;
    float3 rotN = normalize(rot * localN);

    const float camDist = 4.65;
    float invZ = camDist / max(0.65, camDist - rotP.z);
    float2 projXY = rotP.xy * invZ;

    float effectiveR = u.radiusPx * u.scale;
    float2 px = float2(
        u.centerPx.x + projXY.x * effectiveR,
        u.centerPx.y - projXY.y * effectiveR
    );

    float2 ndc = float2(
        (px.x / u.viewportSize.x) * 2.0 - 1.0,
        1.0 - (px.y / u.viewportSize.y) * 2.0
    );

    float normDepth = clamp(0.5 - rotP.z * 0.32, 0.02, 0.98);
    float ndcZ = u.zSliceBase + normDepth * u.zSliceWidth;

    BubbleOut out;
    out.position = float4(ndc, ndcZ, 1.0);
    out.worldNormal = rotN;
    out.localPos = in.position;
    out.uv = in.uv;
    out.partID = in.partID;
    out.viewDir = normalize(float3(-rotP.xy * 0.22, camDist - rotP.z));
    return out;
}

fragment float4 bubbleFragment(
    BubbleOut in [[stage_in]],
    constant BubbleUniforms &u [[buffer(1)]],
    texture2d<float> iconTex [[texture(0)]],
    sampler iconSampler [[sampler(0)]]
) {
    if (u.alpha <= 0.001) {
        discard_fragment();
    }

    float3 N = normalize(in.worldNormal);
    float3 V = normalize(in.viewDir);
    float NdotV = max(0.0, dot(N, V));
    float fresnel = pow(1.0 - NdotV, 2.8);

    // Virtual-gyroscope reactive studio key light: reflections glide smoothly across every glass dome!
    float2 lightDrift = u.gyroOffset * (0.28 * u.gyroStrength);
    float3 keyDir = normalize(float3(-0.28 + lightDrift.x, 0.68 - lightDrift.y * 0.75, 0.92));
    float3 rimLightDir = normalize(float3(0.35 - lightDrift.x * 0.6, -0.78 + lightDrift.y * 0.5, 0.52));

    float2 p = in.localPos.xy;
    float r = length(p);

    bool isRim = (in.partID > 0.45 && in.partID < 1.55);
    bool isBack = (in.partID >= 1.55);

    float3 finalRGB;
    float outAlpha = u.alpha;

    if (isRim) {
        float2 edgeDir = r > 0.0001 ? (p / r) : float2(1.0, 0.0);
        float2 edgeUV = float2(0.5 + edgeDir.x * 0.36, 0.5 - edgeDir.y * 0.36);
        float3 edgeTint = iconTex.sample(iconSampler, edgeUV).rgb;

        // Luminous beveled crystal coin side wall: unmistakable 3D silvery glass band when bubbles tilt 30°-50°!
        float3 glassBase = mix(edgeTint, float3(0.86, 0.91, 0.97), 0.68);
        float diff = 0.62 + 0.38 * max(0.0, dot(N, keyDir));
        float3 H = normalize(keyDir + V);
        float spec = pow(max(0.0, dot(N, H)), 32.0) * 1.05 * u.specularIntensity;
        float bevelRidge = 0.78 + 0.22 * cos(in.localPos.z * 28.0);
        float rimSheen = fresnel * 0.38 * u.rimFresnelGlow;
        finalRGB = glassBase * diff * bevelRidge + float3(0.96, 0.99, 1.0) * (spec + rimSheen);
    } else {
        float2 sampleP = isBack ? float2(-p.x, p.y) : p;

        float r2 = dot(sampleP, sampleP);
        float refractScale = mix(1.0, 0.90 + 0.22 * r2, u.lensRefraction);
        float2 warpedP = sampleP * refractScale;

        float zoom = max(0.65, u.iconCropZoom);
        float2 iconUV = float2(
            0.5 + (warpedP.x * 0.5) / zoom,
            0.5 - (warpedP.y * 0.5) / zoom
        );
        iconUV = clamp(iconUV, 0.002, 0.998);

        float4 iconSample = iconTex.sample(iconSampler, iconUV);
        float3 iconCol = iconSample.rgb;

        float luma = dot(iconCol, float3(0.2126, 0.7152, 0.0722));
        iconCol = clamp(mix(float3(luma), iconCol, u.iconVibrancy + u.hoverGlow * 0.08), 0.0, 1.0);

        if (isBack) {
            float3 milkyGlass = float3(0.88, 0.92, 0.96);
            float frost = clamp(u.backFrostOpacity + 0.14 * r * r, 0.15, 0.96);
            iconCol = mix(iconCol, milkyGlass, frost);
        }

        float sphereLight = 0.85 + 0.19 * max(0.0, dot(N, keyDir)) + u.hoverGlow * 0.04;
        float topToBotGrad = 1.0 + 0.045 * p.y;
        float rimAO = 1.0 - 0.27 * pow(clamp(r, 0.0, 1.0), 2.45);
        float3 shaded = iconCol * sphereLight * topToBotGrad * rimAO;

        // Top Glass Dome Specular Crescent glides subtly with virtual gyro & bubble 3D tilt!
        float specSz = max(0.35, u.specularSize);
        float2 domeSpecCenter = float2(-0.08 + lightDrift.x * 0.42 + u.rotY * 0.35, 0.50 - lightDrift.y * 0.26 - u.rotX * 0.35);
        float2 dSpec = (p - domeSpecCenter) / float2(0.58 * specSz, 0.33 * specSz);
        float domeGlow = exp(-dot(dSpec, dSpec) * 1.85) * smoothstep(0.98, 0.54, r);
        float upperArc = smoothstep(0.14, 0.78, p.y) * smoothstep(0.99, 0.70, r) * (1.0 - smoothstep(0.0, 0.58, abs(p.x - lightDrift.x * 0.25) * 0.88));
        float hoverSpecBoost = 1.0 + u.hoverGlow * 0.24;
        float domeCrescent = (domeGlow * 0.48 + upperArc * 0.20) * u.specularIntensity * hoverSpecBoost;

        float3 H = normalize(keyDir + V);
        float clearcoat = pow(max(0.0, dot(N, H)), 42.0 / specSz) * 0.48 * u.specularIntensity * hoverSpecBoost;

        // Lower Internal Caustic / Rim Bounce Light
        float lowerArc = smoothstep(-0.14, -0.84, p.y) * smoothstep(0.42, 0.93, r) * smoothstep(1.01, 0.90, r);
        float bottomBounce = lowerArc * 0.42 * u.bottomBounceGlow * (1.0 + u.hoverGlow * 0.20);
        float3 bounceTint = mix(iconCol + float3(0.30), float3(0.88, 0.96, 1.0), 0.56);

        // Fresnel crystal perimeter + lively glowing halo when hovered!
        float rimCatch = smoothstep(0.76, 0.99, r) * (0.15 + 0.34 * fresnel + u.hoverGlow * 0.40) * u.rimFresnelGlow;
        float backRimSpec = pow(max(0.0, dot(N, normalize(rimLightDir + V))), 18.0) * 0.16 * u.bottomBounceGlow;

        float specMask = mix(1.0, 0.45, u.isEchoShell);
        float3 glassHighlight = float3(1.0, 1.0, 1.0) * (domeCrescent + clearcoat) * specMask;
        float3 glassBounce = bounceTint * (bottomBounce + backRimSpec) * specMask;
        float3 glassRim = float3(0.92, 0.97, 1.0) * rimCatch * specMask;

        finalRGB = shaded + (1.0 - shaded * 0.48) * glassHighlight + glassBounce + glassRim;
    }

    finalRGB = clamp(finalRGB, 0.0, 1.0);
    return float4(finalRGB * outAlpha, outAlpha);
}

// MARK: - 4. Textured Quad Pass (Retina App Labels)

struct QuadOut {
    float4 position [[position]];
    float2 uv;
};

vertex QuadOut quadVertex(
    uint vid [[vertex_id]],
    constant QuadUniforms &u [[buffer(0)]]
) {
    const float2 uvCorners[4] = {
        float2(0.0, 0.0),
        float2(1.0, 0.0),
        float2(0.0, 1.0),
        float2(1.0, 1.0)
    };
    float2 uv = uvCorners[vid];
    float2 px = u.rectPx.xy + uv * u.rectPx.zw;
    float2 ndc = float2(
        (px.x / u.viewportSize.x) * 2.0 - 1.0,
        1.0 - (px.y / u.viewportSize.y) * 2.0
    );

    QuadOut out;
    out.position = float4(ndc, 0.02, 1.0);
    out.uv = uv;
    return out;
}

fragment float4 labelFragment(
    QuadOut in [[stage_in]],
    constant QuadUniforms &u [[buffer(0)]],
    texture2d<float> labelTex [[texture(0)]],
    sampler linearSampler [[sampler(0)]]
) {
    float4 s = labelTex.sample(linearSampler, in.uv);
    return s * u.alpha;
}

// MARK: - 5. Left-Edge PS Vita Glowing Page Indicator Dots

fragment float4 pageDotFragment(
    QuadOut in [[stage_in]],
    constant QuadUniforms &u [[buffer(0)]]
) {
    if (u.alpha <= 0.001) {
        discard_fragment();
    }

    float2 p = in.uv * 2.0 - 1.0;
    float d = length(p);
    float active = clamp(u.param0, 0.0, 1.0);

    float coreR = 0.33;
    float ringStroke = smoothstep(0.095, 0.025, abs(d - coreR));
    float innerTint = smoothstep(coreR, coreR - 0.06, d) * 0.16;
    float inactiveAlpha = clamp(ringStroke * 0.62 + innerTint, 0.0, 0.72);
    float3 inactiveCol = float3(0.86, 0.93, 1.0);

    float solidCore = smoothstep(coreR + 0.07, coreR - 0.03, d);
    float bloom = exp(-pow(d / 0.56, 2.0)) * 0.75;
    float activeAlpha = clamp(solidCore + bloom * 0.78, 0.0, 1.0);
    float3 activeCol = float3(1.0, 1.0, 1.0);

    float outA = mix(inactiveAlpha, activeAlpha, active) * u.alpha;
    float3 outRGB = mix(inactiveCol, activeCol, active);

    return float4(outRGB * outA, outA);
}

// MARK: - 6. PS Vita Water-Drop Touch / Launch Ripple Ring Pass

fragment float4 rippleFragment(
    QuadOut in [[stage_in]],
    constant QuadUniforms &u [[buffer(0)]]
) {
    if (u.alpha <= 0.001) {
        discard_fragment();
    }

    float2 p = in.uv * 2.0 - 1.0;
    float d = length(p);
    if (d > 1.0) {
        discard_fragment();
    }

    float progress = clamp(u.param0, 0.0, 1.0);
    float intensity = u.param1;

    // Crisp luminous outer glass wave ring + gentle secondary inner water echo
    float ringR = 0.86;
    float thickness = mix(0.09, 0.035, progress);
    float outerRing = exp(-pow((d - ringR) / thickness, 2.0));
    float innerEcho = exp(-pow((d - (ringR - 0.16)) / (thickness * 1.4), 2.0)) * 0.38;
    float softFill = smoothstep(ringR, ringR - 0.28, d) * (1.0 - progress) * 0.12;

    float fade = pow(1.0 - progress, 1.65) * smoothstep(0.0, 0.08, progress);
    float a = clamp((outerRing * 0.78 + innerEcho + softFill) * fade * intensity * u.alpha, 0.0, 0.85);

    float3 col = float3(0.90, 0.97, 1.0);
    return float4(col * a, a);
}
