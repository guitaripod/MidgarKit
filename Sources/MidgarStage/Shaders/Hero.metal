#include <metal_stdlib>
using namespace metal;

struct HeroUniforms {
    float4 viewport;
    float4 content;
    float4 clock;
    float4 style;
    float4 focus;
    float4 events;
    float4 fades;
    float4 reach;
    float4 palette[4];
    float4 spectrum[6];
    float4 glints[8];
};

struct HeroCard {
    float4x4 transform;
    float4 shape;
    float4 light;
    float4 shadow;
};

struct HeroVaryings {
    float4 position [[position]];
    float2 uv;
};

struct HeroMoteVaryings {
    float4 position [[position]];
    float2 local;
    float4 colour;
};

struct HeroCardVaryings {
    float4 position [[position]];
    float2 local;
};

static float heroHash(float2 p) {
    p = fract(p * float2(127.1, 311.7));
    p += dot(p, p + 34.23);
    return fract(p.x * p.y);
}

static float3 heroSeed(uint n) {
    n = (n ^ 61u) ^ (n >> 16);
    n *= 9u;
    n ^= n >> 4;
    n *= 0x27d4eb2du;
    n ^= n >> 15;
    uint a = n * 1664525u + 1013904223u;
    uint b = a * 1664525u + 1013904223u;
    return float3(float(n & 0xffffu), float(a >> 16), float(b >> 16)) / 65535.0;
}

static float heroNoise(float2 p) {
    float2 i = floor(p);
    float2 f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    float a = heroHash(i);
    float b = heroHash(i + float2(1.0, 0.0));
    float c = heroHash(i + float2(0.0, 1.0));
    float d = heroHash(i + float2(1.0, 1.0));
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

static float heroFbm(float2 p) {
    float value = 0.0;
    float amplitude = 0.5;
    for (int octave = 0; octave < 3; octave++) {
        value += amplitude * heroNoise(p);
        p = p * 2.07 + float2(1.7, 9.2);
        amplitude *= 0.5;
    }
    return value / 0.875;
}

static float heroRoundDistance(float2 p, float2 halfSize) {
    float2 reach = max(halfSize, float2(0.02));
    return (length(p / reach) - 1.0) * min(reach.x, reach.y);
}

static float heroBoxDistance(float2 p, float2 halfSize, float radius) {
    float2 q = abs(p) - (halfSize - radius);
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
}

static float3 heroCycle(constant HeroUniforms &u, float x) {
    float scaled = fract(x) * 4.0;
    int index = int(scaled);
    float f = scaled - float(index);
    f = f * f * (3.0 - 2.0 * f);
    return mix(u.palette[index & 3].rgb, u.palette[(index + 1) & 3].rgb, f);
}

static float3 heroRamp(constant HeroUniforms &u, float x) {
    float scaled = clamp(x, 0.0, 1.0) * 3.0;
    int index = min(int(scaled), 2);
    float f = scaled - float(index);
    f = f * f * (3.0 - 2.0 * f);
    return mix(u.palette[index].rgb, u.palette[index + 1].rgb, f);
}

static float3 heroSaturated(float3 colour, float amount) {
    float luma = dot(colour, float3(0.2126, 0.7152, 0.0722));
    return max(mix(float3(luma), colour, amount), 0.0);
}

static float3 heroLit(float3 colour) {
    float luma = dot(colour, float3(0.2126, 0.7152, 0.0722));
    float lift = clamp(0.55 / max(luma, 0.03), 1.0, 5.0);
    return min(colour * lift, float3(1.0));
}

static float heroEdgeFade(float2 uv, constant HeroUniforms &u) {
    float top = smoothstep(0.0, max(u.fades.x, 0.0001), uv.y);
    float bottom = smoothstep(0.0, max(u.fades.y, 0.0001), 1.0 - uv.y);
    float sides = smoothstep(0.0, max(u.fades.z, 0.0001), uv.x) * smoothstep(0.0, max(u.fades.z, 0.0001), 1.0 - uv.x);
    return top * bottom * sides;
}

static float heroThinning(float2 uv, constant HeroUniforms &u) {
    float side = max(u.fades.z * 2.6, 0.15);
    float top = u.reach.y > 0.5 ? u.fades.x * 1.5 : max(u.fades.x * 2.6, 0.22);
    return smoothstep(0.0, side, min(uv.x, 1.0 - uv.x)) * smoothstep(0.0, max(top, 0.0001), uv.y);
}

static float2 heroContentPoint(float2 uv, constant HeroUniforms &u) {
    float2 stage = float2((uv.x * 2.0 - 1.0) * u.viewport.z, 1.0 - uv.y * 2.0);
    return (stage - u.content.yz) / u.content.x;
}

static float heroEased(float d, float ease) {
    return d < ease ? d * d / (2.0 * ease) : d - ease * 0.5;
}

static float heroRiseStart(constant HeroUniforms &u) {
    bool isBareSun = u.style.x > 2.5 && u.style.x < 3.5 && u.focus.z <= 0.0;
    return isBareSun ? 0.66 : clamp(u.focus.y + length(u.focus.zw) * 0.9 + 0.04, 0.25, 0.7);
}

static float2 heroRisen(float2 p, constant HeroUniforms &u) {
    if (u.reach.y < 0.5) {
        return p;
    }
    float from = heroRiseStart(u);
    float settled = max(0.82, from + 0.12);
    float ease = 0.3;
    float whole = max(u.reach.x - from, 0.0001);
    float pressed = clamp((u.reach.x - settled) / heroEased(whole, ease), 0.0, 0.95);
    return float2(p.x, p.y - pressed * heroEased(max(p.y - from, 0.0), ease));
}

static float heroHaze(float2 p, float t, constant HeroUniforms &u) {
    float span = u.reach.x - 1.0;
    if (u.reach.y < 0.5 || span <= 0.0) {
        return 0.0;
    }
    float climb = clamp((p.y - 1.0) / span, 0.0, 1.0);
    float body = smoothstep(u.focus.y - 0.25, 0.85, p.y) * mix(1.0, 0.66, climb);
    float width = u.content.w * mix(0.6, 1.0, smoothstep(0.0, 1.0 + span, p.y));
    float across = exp(-pow(p.x / width, 2.0) * 1.2);
    float cloud = 0.42 + 0.58 * heroFbm(float2(p.x * 0.85 + t * 0.02, p.y * 0.5 - t * 0.045));
    float veil = 0.6 + 0.4 * heroFbm(float2(p.x * 2.4 - t * 0.03, p.y * 0.28 + 4.0 - t * 0.02));
    return smoothstep(0.0, 0.25, span) * body * across * cloud * veil;
}

static float4 heroGlow(float2 p, float outside, float t, constant HeroUniforms &u, texture2d<float> picture, sampler pictureSampler, thread float3 &tint) {
    float2 q = p - u.focus.xy;
    float2 halfSize = max(u.focus.zw, float2(0.04));
    float2 swirl = float2(
        heroFbm(p * 1.25 + float2(t * 0.05, -t * 0.035)),
        heroFbm(p * 1.25 + float2(5.2 - t * 0.04, 1.3 + t * 0.045))
    ) - 0.5;
    float3 colour;
    if (u.style.w > 0.5) {
        float2 drifted = q + swirl * (0.3 + 0.55 * outside);
        float2 nearest = clamp(drifted, -halfSize * 0.78, halfSize * 0.78);
        float2 uv = float2(nearest.x / (2.0 * halfSize.x) + 0.5, 0.5 - nearest.y / (2.0 * halfSize.y));
        float3 edge = picture.sample(pictureSampler, uv, level(u.fades.w)).rgb;
        float3 body = picture.sample(pictureSampler, uv * 0.6 + 0.2, level(u.fades.w + 1.5)).rgb;
        float3 whole = picture.sample(pictureSampler, float2(0.5), level(20.0)).rgb;
        colour = heroLit(heroSaturated(mix(mix(whole, body, 0.5), edge, 0.42), 1.45));
    } else {
        float blobs = heroFbm(p * 0.62 + float2(t * 0.022, -t * 0.016));
        colour = heroCycle(u, blobs * 1.15 + swirl.x * 0.7 + t * 0.008);
    }
    float energy = u.clock.z;
    float2 heading = normalize(q + float2(0.0001, 0.0));
    float lobes = heroFbm(heading * 1.5 + swirl * 0.7 + float2(t * 0.03, -t * 0.02));
    bool hasCard = u.focus.z > 0.0;
    float reach = (hasCard ? 2.1 - 0.55 * energy : 1.25) * mix(0.5, 1.55, lobes);
    float glow = exp(-outside * reach) * (0.95 + 0.3 * energy);
    float rays = heroFbm(heading * 2.3 + swirl * 1.2 + float2(outside * 0.45 - t * 0.07, t * 0.05));
    rays = smoothstep(0.46, 0.86, rays) * exp(-outside * 1.15) * (0.5 + 0.3 * energy) * (hasCard ? 1.0 : smoothstep(0.0, 0.5, outside) * 0.6);
    float intensity = clamp(glow * 0.92 + rays * 0.8, 0.0, 1.0);
    tint = colour;
    return float4(min(colour * (glow + rays), float3(1.0)), intensity);
}

static float2 heroCurtain(float2 p, float height, float t, float seed) {
    float sway = heroFbm(float2(p.x * 0.6 + t * 0.03 + seed, t * 0.02 + seed * 2.0)) - 0.5;
    float x = p.x + sway * 1.1 + (p.y + 1.0) * 0.14 * sin(t * 0.07 + seed);
    float fold = 0.3 + 0.7 * smoothstep(0.22, 0.76, heroFbm(float2(x * 1.15 + seed * 3.0, t * 0.045)));
    float streak = heroFbm(float2(x * 6.0 + seed, p.y * 0.45 - t * 0.18));
    float base = -0.8 + 0.42 * (heroFbm(float2(x * 0.8 + seed, 3.0 + t * 0.03)) - 0.5);
    float rise = smoothstep(base - 0.05, base + 0.3, height);
    float fall = exp(-max(height - base, 0.0) * 1.0);
    float hem = exp(-pow((height - base - 0.16) / 0.2, 2.0)) * 0.5;
    return float2(fold * rise * (fall + hem) * (0.5 + 0.8 * streak), (height - base) * 0.5 + fold * 0.2);
}

static float4 heroAurora(float2 p, float2 risen, float t, constant HeroUniforms &u) {
    float2 near = heroCurtain(p, risen.y, t, 0.0);
    float2 far = heroCurtain(p * float2(0.8, 1.0) + float2(0.9, 0.12), risen.y + 0.12, t * 0.8, 4.7);
    far.x *= 0.75;
    float intensity = (near.x + far.x) * (1.0 + 0.4 * u.clock.z);
    float3 colour = (heroRamp(u, near.y) * near.x + heroRamp(u, far.y + 0.18) * far.x) / max(near.x + far.x, 0.001);
    return float4(colour, clamp(intensity * 1.2, 0.0, 1.0));
}

static float4 heroNebula(float2 p, float2 risen, float t, constant HeroUniforms &u) {
    float2 w = p * 0.72 + float2(t * 0.011, -t * 0.007);
    float2 warp = float2(heroFbm(w * 1.5 + 1.3), heroFbm(w * 1.5 + 7.9)) - 0.5;
    float2 v = w + warp * 1.3;
    float body = heroFbm(v + t * 0.006);
    float veins = 1.0 - abs(heroFbm(v * 2.2 - warp * 0.8 + 3.1) * 2.0 - 1.0);
    veins = veins * veins * veins;
    float lanes = smoothstep(0.44, 0.66, heroFbm(v * 1.7 + 5.7));
    float2 e = float2(risen.x, risen.y > 0.0 ? risen.y * mix(1.0, 0.74, u.reach.y) : risen.y) / float2(u.content.w * 1.06, 1.02);
    float reach = length(e) + (body - 0.5) * 0.7;
    float envelope = 1.0 - smoothstep(0.42, 1.08, reach);
    float density = smoothstep(0.16, 0.6, body) * envelope;
    float3 colour = mix(u.palette[1].rgb, u.palette[2].rgb, smoothstep(0.32, 0.7, heroFbm(v * 0.8 + 9.0)));
    colour = mix(colour, u.palette[0].rgb, smoothstep(0.5, 0.78, body) * 0.75);
    colour = min(colour + u.palette[3].rgb * veins * 0.45, float3(1.0));
    float intensity = density * (0.5 + 0.9 * veins) * (1.0 - 0.5 * lanes) * (1.0 + 0.35 * u.clock.z);
    return float4(colour, clamp(intensity, 0.0, 1.0));
}

static float4 heroSun(float2 p, float2 risen, float t, constant HeroUniforms &u) {
    bool behindCard = u.focus.z > 0.0;
    float2 centre = behindCard ? u.focus.xy : float2(0.0, 0.08);
    float radius = behindCard ? length(u.focus.zw) * 0.86 : 0.5;
    float2 s = risen - centre;
    float r = length(s);
    float disc = smoothstep(radius + 0.012, radius - 0.012, r);
    float limb = sqrt(max(1.0 - (r * r) / (radius * radius), 0.0));
    float grain = heroFbm(s * 7.0 + float2(t * 0.05, -t * 0.03));
    float beyond = max(r - radius, 0.0);
    float corona = exp(-beyond * 2.3);
    float2 heading = s / max(r, 0.0001);
    float beams = heroFbm(heading * 3.1 + float2(t * 0.03 + r * 0.25, -t * 0.05));
    beams = smoothstep(0.4, 0.84, beams) * exp(-beyond * 0.95);
    float3 surface = mix(u.palette[0].rgb, u.palette[1].rgb, grain * 0.7 + 0.3 * (1.0 - limb));
    float3 colour = mix(mix(u.palette[1].rgb, u.palette[2].rgb, clamp(beyond * 1.3, 0.0, 1.0)), surface, disc);
    float intensity = max(disc, corona * 0.82 + beams * 0.55) * (1.0 + 0.3 * u.clock.z);
    return float4(colour, clamp(intensity, 0.0, 1.0));
}

static float4 heroWaves(float2 p, float2 risen, float t, constant HeroUniforms &u) {
    float3 colour = float3(0.0);
    float intensity = 0.0;
    float energy = u.clock.z;
    for (int k = 0; k < 4; k++) {
        float fk = float(k);
        float frequency = 1.05 + fk * 0.5;
        float speed = 0.24 + fk * 0.08;
        float amplitude = 0.3 - fk * 0.04 + 0.12 * energy;
        float y = amplitude * sin(p.x * frequency + t * speed + fk * 1.7)
            + 0.11 * sin(p.x * frequency * 2.3 - t * speed * 1.4 + fk);
        y += (fk - 1.5) * 0.17;
        float d = abs(p.y - y);
        float line = exp(-d * d / 0.00045);
        float halo = exp(-d * 5.6) * 0.42;
        float shimmer = 0.68 + 0.32 * sin(p.x * (1.3 + fk * 0.45) - t * (0.2 + fk * 0.05) + fk * 2.3);
        float air = u.reach.y * exp(-max(risen.y - y, 0.0) * 1.8) * smoothstep(0.0, 0.05, p.y - y) * 0.27 * shimmer;
        float weight = line + halo + air;
        colour += u.palette[k].rgb * weight;
        intensity += weight;
    }
    colour /= max(intensity, 0.001);
    return float4(colour, clamp(intensity * 0.82, 0.0, 1.0));
}

constant int heroSpectrumBands = 24;
constant int heroSpectrumBars = 48;

static float heroBand(constant HeroUniforms &u, int band) {
    int clamped = clamp(band, 0, heroSpectrumBands - 1);
    return u.spectrum[clamped >> 2][clamped & 3];
}

static float heroBarValue(constant HeroUniforms &u, int bar, float t, float quiet) {
    int band = bar < heroSpectrumBands ? heroSpectrumBands - 1 - bar : bar - heroSpectrumBands;
    float fromMiddle = abs(float(bar) - (float(heroSpectrumBars) - 1.0) * 0.5) / float(heroSpectrumBands);
    float ripple = 0.5 + 0.5 * sin(t * 1.7 - fromMiddle * 7.5);
    float resting = mix(0.05, 0.15, ripple) * (1.0 - fromMiddle * 0.55);
    return max(max(heroBand(u, band), 0.05), resting * quiet);
}

static float4 heroSpectrum(float2 p, float t, constant HeroUniforms &u) {
    float span = u.content.w * 0.88;
    float slot = 2.0 * span / float(heroSpectrumBars);
    float halfWidth = slot * (1.0 - 0.44) * 0.5;
    float baseline = -0.08;
    float tallest = 0.86;
    float energy = u.clock.z;
    float quiet = 1.0 - smoothstep(0.02, 0.3, energy);
    float column = (p.x + span) / slot;
    int nearest = int(floor(column));
    float aa = max(fwidth(p.x), 0.0004) * 0.9;
    float core = 0.0;
    float halo = 0.0;
    float3 colour = float3(0.0);
    float weight = 0.0;
    float envelope = 0.0;
    float envelopeWeight = 0.0;
    for (int k = -2; k <= 2; k++) {
        int bar = nearest + k;
        if (bar < 0 || bar >= heroSpectrumBars) {
            continue;
        }
        float value = heroBarValue(u, bar, t, quiet);
        float centre = -span + (float(bar) + 0.5) * slot;
        float halfHeight = max(value * tallest, halfWidth);
        float2 q = float2(p.x - centre, p.y - baseline);
        float d = heroBoxDistance(q, float2(halfWidth, halfHeight), halfWidth);
        float reflection = q.y < 0.0 ? mix(1.0, 0.4, smoothstep(0.0, tallest, -q.y)) : 1.0;
        float body = (1.0 - smoothstep(-aa, aa, d)) * reflection;
        float glow = exp(-max(d, 0.0) * mix(26.0, 18.0, energy)) * (0.22 + 0.38 * value) * reflection;
        float3 hue = heroRamp(u, abs(centre) / span);
        float tip = smoothstep(0.3, 1.0, abs(q.y) / max(halfHeight, 0.001));
        hue = mix(hue, heroLit(hue), 0.3 + 0.5 * tip * value);
        float share = max(body, glow);
        colour += hue * share;
        weight += share;
        core = max(core, body);
        halo = max(halo, glow);
        float near = exp(-pow((column - float(bar) - 0.5) / 1.6, 2.0));
        envelope += value * near;
        envelopeWeight += near;
    }
    envelope /= max(envelopeWeight, 0.001);
    float across = clamp(abs(p.x) / span, 0.0, 1.0);
    float rise = p.y - baseline;
    float bloom = exp(-pow(rise / (0.18 + 0.75 * envelope), 2.0)) * envelope * (0.08 + 0.2 * energy) * (1.0 - smoothstep(0.75, 1.08, across));
    float3 bloomColour = heroRamp(u, across);
    colour = (colour + bloomColour * bloom) / max(weight + bloom, 0.001);
    float intensity = clamp(core + halo * (1.0 - core) * 0.8 + bloom * (1.0 - core), 0.0, 1.0);
    return float4(colour, intensity);
}

constant float2 heroGlyphFrom[12] = {
    float2(0.0, 0.0), float2(0.08, 0.5), float2(0.0, 1.0), float2(0.0, 0.0),
    float2(1.0, 0.0), float2(1.0, 0.3), float2(0.5, 0.0), float2(0.15, 0.22),
    float2(0.58, 0.55), float2(0.0, 0.5), float2(1.0, 0.5), float2(0.5, 0.5)
};
constant float2 heroGlyphTo[12] = {
    float2(1.0, 0.0), float2(0.92, 0.5), float2(1.0, 1.0), float2(0.0, 0.55),
    float2(1.0, 0.55), float2(0.22, 1.0), float2(0.5, 1.0), float2(0.42, 0.42),
    float2(0.95, 0.95), float2(0.0, 1.0), float2(1.0, 1.0), float2(0.1, 0.95)
};
constant uint heroGlyphMirrored = 0x80000000u;

static float heroSegment(float2 p, float2 a, float2 b) {
    float2 pa = p - a;
    float2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.0001), 0.0, 1.0);
    return length(pa - ba * h);
}

static uint heroGlyphCode(uint seed) {
    float3 a = heroSeed(seed);
    float3 b = heroSeed(seed + 7919u);
    uint code = (1u << uint(a.x * 11.99)) | (1u << uint(a.y * 11.99)) | (1u << uint(a.z * 11.99));
    if (b.x < 0.55) {
        code |= 1u << uint(b.y * 11.99);
    }
    return b.z < 0.5 ? code | heroGlyphMirrored : code;
}

static float heroGlyph(float2 p, float2 box, uint code) {
    if ((code & heroGlyphMirrored) != 0u) {
        p.x = box.x - p.x;
    }
    float d = 10000.0;
    for (int k = 0; k < 12; k++) {
        if (((code >> uint(k)) & 1u) != 0u) {
            d = min(d, heroSegment(p, heroGlyphFrom[k] * box, heroGlyphTo[k] * box));
        }
    }
    return d;
}

static float3 heroGlint(constant HeroUniforms &u, float x) {
    int count = max(int(u.reach.w + 0.5), 1);
    float scaled = fract(x) * float(count);
    int index = min(int(scaled), count - 1);
    float f = scaled - float(index);
    return mix(u.glints[index].rgb, u.glints[(index + 1) % count].rgb, f);
}

static void heroRainLayer(
    float2 pt, float t, constant HeroUniforms &u, float cell, float pace, float strength, uint salt,
    thread float3 &colour, thread float &weight, thread float &intensity
) {
    float2 size = float2(cell * 0.72, cell);
    float column = floor(pt.x / size.x);
    float row = floor(pt.y / size.y);
    float rows = max(u.viewport.y / max(u.viewport.w, 0.5) / size.y, 4.0);
    float2 pad = size * float2(0.2, 0.15);
    float2 box = size - pad * 2.0;
    float2 inBox = pt - float2(column, row) * size - pad;
    float aa = max(fwidth(pt.x), 0.05) * 0.75;
    float stroke = max(cell * 0.085, 0.8);
    float2 fromEdge = min(inBox + pad, box + pad - inBox);
    float edge = smoothstep(0.0, 1.0, min(fromEdge.x / pad.x, fromEdge.y / pad.y));
    uint lane = uint(column + 8192.0);
    for (uint stream = 0u; stream < 2u; stream++) {
        float3 s = heroSeed(lane * 3u + stream * 104729u + salt);
        float3 m = heroSeed(lane * 5u + stream * 15485863u + salt + 31u);
        float trail = mix(7.0, 20.0, s.y);
        float period = rows * mix(0.75, 1.6, s.x) + trail;
        float speed = mix(4.0, 9.5, s.z) * pace;
        float head = floor(t * speed + m.x * period * 3.0);
        float ahead = head - row;
        float behind = ahead - period * floor(ahead / period);
        if (behind >= trail) {
            continue;
        }
        float fade = 1.0 - behind / trail;
        bool isHead = behind < 0.5;
        uint cellSeed = (lane * 73856093u) ^ (uint(row + 8192.0) * 19349663u) ^ (salt * 83492791u);
        float3 c = heroSeed(cellSeed);
        float flicker = mix(0.12, 2.6, c.x * c.x * c.x);
        uint code = heroGlyphCode(cellSeed + uint(floor(t * flicker + c.y * 10.0)) * 2654435761u);
        float d = heroGlyph(inBox, box, code);
        float ink = 1.0 - smoothstep(stroke * 0.5 - aa, stroke * 0.5 + aa, d);
        float halo = exp(-max(d - stroke * 0.5, 0.0) / (cell * 0.07)) * 0.32 * edge;
        bool glints = m.y < u.reach.z;
        float3 hue = glints
            ? mix(heroGlint(u, m.z + row * 0.07 - t * 0.3), heroLit(heroGlint(u, m.z + row * 0.07 - t * 0.3)), 0.45)
            : mix(heroRamp(u, m.z * 0.12), u.palette[2].rgb, (1.0 - fade) * 0.45);
        if (isHead) {
            hue = mix(heroLit(hue), float3(1.0), 0.6);
        }
        float tail = glints ? fade : fade * fade;
        float value = (ink + halo * (1.0 - ink)) * strength * (isHead ? 1.0 : 0.88 * tail);
        colour += hue * value;
        weight += value;
        intensity = max(intensity, value);
    }
}

static float4 heroRain(float2 uv, float t, constant HeroUniforms &u) {
    float2 pt = uv * u.viewport.xy / max(u.viewport.w, 0.5);
    float3 colour = float3(0.0);
    float weight = 0.0;
    float intensity = 0.0;
    heroRainLayer(pt + float2(3.0, 5.0), t, u, 9.0, 0.6, 0.4, 17u, colour, weight, intensity);
    heroRainLayer(pt, t, u, 14.0, 1.0, 1.0, 0u, colour, weight, intensity);
    return float4(colour / max(weight, 0.001), clamp(intensity, 0.0, 1.0));
}

static float heroRainThinning(float2 uv, constant HeroUniforms &u) {
    float side = max(u.fades.z * 2.6, 0.0001);
    float frameTop = clamp((1.0 - u.content.x - u.content.z) * 0.5, 0.0, 1.0);
    float top = u.reach.y > 0.5
        ? smoothstep(0.0, max(u.fades.x * 1.5, 0.0001), uv.y)
        : smoothstep(frameTop * 0.25, max(frameTop, 0.0001), uv.y);
    return smoothstep(0.0, side, min(uv.x, 1.0 - uv.x)) * top;
}

vertex HeroVaryings hero_screen_vertex(uint vertexID [[vertex_id]]) {
    float2 positions[3] = { float2(-1.0, -1.0), float2(3.0, -1.0), float2(-1.0, 3.0) };
    HeroVaryings out;
    out.position = float4(positions[vertexID], 0.0, 1.0);
    out.uv = float2(positions[vertexID].x * 0.5 + 0.5, 0.5 - positions[vertexID].y * 0.5);
    return out;
}

static float heroOutside(float2 q, constant HeroUniforms &u) {
    if (u.focus.z <= 0.0) {
        return max(length(q / float2(u.content.w * 0.8, 0.62)) - 0.45, 0.0) * 0.7;
    }
    return max(u.clock.w > 0.5 ? heroRoundDistance(q, u.focus.zw * 0.82) : heroBoxDistance(q, u.focus.zw, 0.06), 0.0);
}

fragment float4 hero_light_fragment(
    HeroVaryings in [[stage_in]],
    constant HeroUniforms &u [[buffer(0)]],
    texture2d<float> picture [[texture(0)]],
    sampler pictureSampler [[sampler(0)]]
) {
    float2 p = heroContentPoint(in.uv, u);
    float2 risen = heroRisen(p, u);
    float t = u.clock.x;
    int kind = int(u.style.x + 0.5);
    bool hasCard = u.focus.z > 0.0;
    float outside = heroOutside(risen - u.focus.xy, u);
    float spread = hasCard ? heroOutside(p - u.focus.xy, u) : max(length(p - u.focus.xy) - 0.4, 0.0);
    float2 q = risen - u.focus.xy;

    float4 light;
    float3 tint;
    if (kind == 1) {
        light = heroAurora(p, risen, t, u);
        tint = light.rgb;
    } else if (kind == 2) {
        light = heroNebula(p, risen, t, u);
        tint = light.rgb;
    } else if (kind == 3) {
        light = heroSun(p, risen, t, u);
        tint = light.rgb;
    } else if (kind == 4) {
        light = heroWaves(p, risen, t, u);
        tint = light.rgb;
    } else if (kind == 5) {
        light = heroSpectrum(p, t, u);
        tint = light.rgb;
    } else if (kind == 6) {
        light = heroRain(in.uv, t, u);
        tint = light.rgb;
    } else {
        light = heroGlow(p, outside, t, u, picture, pictureSampler, tint);
    }

    float hazes[7] = { 0.62, 0.2, 0.34, 0.3, 0.34, 0.3, 0.0 };
    float haze = heroHaze(p, t, u) * hazes[clamp(kind, 0, 6)] * (1.0 + 0.3 * u.clock.z);
    float intensity = 1.0 - (1.0 - light.a) * (1.0 - haze);
    float3 colour = (light.rgb * light.a + tint * haze * (1.0 - light.a)) / max(intensity, 0.001);
    if (kind != 0 && hasCard) {
        float2 heading = normalize(q + float2(0.0001, 0.0));
        float lobes = heroFbm(heading * 1.5 + float2(t * 0.03, -t * 0.02));
        float halo = exp(-outside * mix(2.6, 6.0, lobes)) * 0.3;
        float3 haloColour = mix(heroLit(colour), heroLit(u.palette[0].rgb), 0.5);
        colour = mix(colour, haloColour, halo / max(intensity + halo, 0.001));
        intensity = clamp(intensity + halo, 0.0, 1.0);
    }

    float pulse = u.events.x;
    if (pulse >= 0.0) {
        float age = pulse / 0.9;
        float swell = exp(-pow((spread - age * 1.5) / (0.22 + 0.4 * age), 2.0)) * (1.0 - age) * (1.0 - age);
        colour = mix(colour, mix(heroLit(colour), float3(1.0), 0.2), swell * 0.5);
        intensity = clamp(intensity + swell * 0.42, 0.0, 1.0);
    }

    float celebration = u.events.y;
    if (celebration >= 0.0) {
        float bloom = exp(-celebration * 1.6);
        float wave = exp(-pow((spread - celebration * 1.3) / (0.3 + 0.5 * celebration), 2.0)) * bloom;
        colour = mix(colour, mix(heroLit(colour), float3(1.0), 0.45), clamp(wave * 0.6 + bloom * 0.15, 0.0, 1.0));
        intensity = clamp(intensity * (1.0 + 0.5 * bloom) + wave * 0.55, 0.0, 1.0);
    }

    float thinning = kind == 6 ? heroRainThinning(in.uv, u) : heroThinning(in.uv, u);
    intensity *= kind == 5 ? sqrt(thinning) : thinning;
    if (u.style.y < 0.5 && kind == 5) {
        colour = heroSaturated(colour, 1.3);
        intensity *= 0.94;
    } else if (u.style.y < 0.5) {
        colour = heroSaturated(colour, 1.5);
        intensity = pow(intensity, 1.35) * 0.62;
    }
    return float4(colour * intensity, intensity);
}

fragment float4 hero_composite_fragment(
    HeroVaryings in [[stage_in]],
    constant HeroUniforms &u [[buffer(0)]],
    texture2d<float> light [[texture(0)]],
    sampler lightSampler [[sampler(0)]]
) {
    float4 colour = light.sample(lightSampler, in.uv);
    colour *= heroEdgeFade(in.uv, u) * u.clock.y;
    float dither = (heroHash(in.position.xy) - 0.5) / 255.0;
    colour.rgb = clamp(colour.rgb + dither * colour.a, float3(0.0), float3(colour.a));
    return colour;
}

vertex HeroMoteVaryings hero_mote_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant HeroUniforms &u [[buffer(0)]]
) {
    float2 corners[4] = { float2(-1.0, -1.0), float2(1.0, -1.0), float2(-1.0, 1.0), float2(1.0, 1.0) };
    float3 seed = heroSeed(instanceID);
    float3 more = heroSeed(instanceID + 7919u);
    float t = u.clock.x;
    float aspect = u.viewport.z;
    int kind = int(u.style.z + 0.5);
    float depth = seed.z;
    float2 pos;
    float size;
    float alpha;
    float3 colour;
    if (kind == 2) {
        pos = float2((seed.x * 2.0 - 1.0) * aspect * 1.05, seed.y * 2.2 - 1.1);
        size = mix(0.8, 2.6, pow(more.x, 3.0));
        float twinkle = 0.62 + 0.38 * sin(t * (0.7 + more.y * 2.3) + seed.z * 50.0);
        alpha = (0.35 + 0.65 * more.x) * twinkle;
        colour = mix(float3(1.0), heroCycle(u, more.z), 0.3);
    } else if (kind == 3) {
        float life = fract(more.x + t * (0.05 + 0.09 * seed.y));
        pos = float2((seed.x * 2.0 - 1.0) * aspect, mix(-1.15, 1.0, life));
        pos.x += (0.1 + 0.2 * life) * sin(t * (0.6 + more.y) + seed.z * 6.2832);
        size = mix(1.3, 4.2, depth) * (1.0 - 0.5 * life);
        float flicker = 0.72 + 0.28 * sin(t * 9.0 * (0.5 + more.z) + seed.x * 30.0);
        alpha = smoothstep(0.0, 0.08, life) * pow(1.0 - life, 1.3) * flicker;
        colour = mix(mix(u.palette[0].rgb, float3(1.0), 0.35), u.palette[1].rgb, life);
    } else if (kind == 4) {
        float life = fract(more.x + t * (0.03 + 0.05 * depth));
        pos = float2((seed.x * 2.0 - 1.0) * aspect * 1.1 + 0.25 * life, mix(1.15, -1.15, life));
        pos.x += 0.08 * sin(t * (0.5 + more.y) + seed.y * 6.2832);
        size = mix(1.4, 4.6, depth * depth);
        alpha = (0.3 + 0.6 * depth) * smoothstep(0.0, 0.1, life) * smoothstep(1.0, 0.85, life);
        colour = mix(float3(1.0), heroCycle(u, seed.y), 0.25);
    } else {
        float life = fract(more.x + t * (0.018 + 0.03 * depth));
        pos = float2((seed.x * 2.0 - 1.0) * aspect * 1.05, mix(-1.1, 1.1, life));
        pos.x += 0.1 * sin(t * (0.2 + more.y * 0.3) + seed.y * 6.2832);
        size = mix(1.1, 3.8, depth * depth);
        float twinkle = 0.6 + 0.4 * sin(t * (0.9 + more.z * 1.6) + seed.x * 40.0);
        alpha = (0.25 + 0.6 * depth) * smoothstep(0.0, 0.12, life) * smoothstep(1.0, 0.8, life) * twinkle;
        colour = mix(float3(1.0), heroCycle(u, seed.y), 0.45);
    }
    pos += u.events.zw * (0.03 + 0.1 * depth);
    if (u.style.y < 0.5) {
        colour = heroSaturated(colour * 0.82, 1.5);
        alpha *= 0.7;
    }
    float2 centre = float2(pos.x / aspect, pos.y);
    float2 uv = float2(centre.x * 0.5 + 0.5, 0.5 - centre.y * 0.5);
    float2 extent = size * 2.4 * u.viewport.w * 2.0 / u.viewport.xy;
    HeroMoteVaryings out;
    out.position = float4(centre + corners[vertexID] * extent, 0.0, 1.0);
    out.local = corners[vertexID];
    out.colour = float4(colour, alpha * heroEdgeFade(uv, u) * u.clock.y);
    return out;
}

vertex HeroMoteVaryings hero_spark_vertex(
    uint vertexID [[vertex_id]],
    uint instanceID [[instance_id]],
    constant HeroUniforms &u [[buffer(0)]]
) {
    float2 corners[4] = { float2(-1.0, -1.0), float2(1.0, -1.0), float2(-1.0, 1.0), float2(1.0, 1.0) };
    float3 seed = heroSeed(instanceID + 104729u);
    float age = max(u.events.y, 0.0);
    float aspect = u.viewport.z;
    float angle = seed.x * 6.2832;
    float speed = 0.9 + 1.9 * seed.y;
    float travelled = speed * (1.0 - exp(-age * 2.4)) / 2.4;
    float2 start = u.focus.xy * u.content.x + u.content.yz;
    float2 pos = start + float2(cos(angle), sin(angle)) * travelled * u.content.x;
    pos.y -= 0.32 * age * age * u.content.x;
    float fade = clamp(1.0 - age / 2.2, 0.0, 1.0);
    float size = mix(1.8, 5.2, seed.z) * (0.6 + 0.4 * fade);
    float3 colour = mix(heroCycle(u, seed.z), float3(1.0), 0.45);
    float2 centre = float2(pos.x / aspect, pos.y);
    float2 uv = float2(centre.x * 0.5 + 0.5, 0.5 - centre.y * 0.5);
    float2 extent = size * 2.4 * u.viewport.w * 2.0 / u.viewport.xy;
    HeroMoteVaryings out;
    out.position = float4(centre + corners[vertexID] * extent, 0.0, 1.0);
    out.local = corners[vertexID];
    out.colour = float4(colour, fade * fade * heroEdgeFade(uv, u) * u.clock.y * step(0.0, u.events.y));
    return out;
}

fragment float4 hero_mote_fragment(HeroMoteVaryings in [[stage_in]]) {
    float falloff = exp(-dot(in.local, in.local) * 5.5);
    float alpha = clamp(falloff * in.colour.a, 0.0, 1.0);
    return float4(in.colour.rgb * alpha, alpha);
}

vertex HeroCardVaryings hero_card_vertex(
    uint vertexID [[vertex_id]],
    constant HeroCard &card [[buffer(1)]]
) {
    float2 corners[4] = { float2(-0.5, -0.5), float2(0.5, -0.5), float2(-0.5, 0.5), float2(0.5, 0.5) };
    HeroCardVaryings out;
    out.local = corners[vertexID];
    out.position = card.transform * float4(corners[vertexID], 0.0, 1.0);
    return out;
}

vertex HeroCardVaryings hero_shadow_vertex(
    uint vertexID [[vertex_id]],
    constant HeroCard &card [[buffer(1)]]
) {
    float2 corners[4] = { float2(-0.5, -0.5), float2(0.5, -0.5), float2(-0.5, 0.5), float2(0.5, 0.5) };
    float2 size = float2(card.shape.x, 1.0);
    float2 grown = corners[vertexID] * (1.0 + 4.0 * card.shadow.z / size) + card.shadow.xy / size;
    HeroCardVaryings out;
    out.local = grown;
    out.position = card.transform * float4(grown, 0.0, 1.0);
    return out;
}

fragment float4 hero_card_fragment(
    HeroCardVaryings in [[stage_in]],
    constant HeroUniforms &u [[buffer(0)]],
    constant HeroCard &card [[buffer(1)]],
    texture2d<float> picture [[texture(0)]],
    sampler pictureSampler [[sampler(0)]]
) {
    float2 size = float2(card.shape.x, 1.0);
    float2 q = in.local * size;
    float2 uv = float2(in.local.x + 0.5, 0.5 - in.local.y);
    float4 texel = picture.sample(pictureSampler, uv, bias(card.shape.z));
    float fade = heroEdgeFade(in.position.xy / u.viewport.xy, u) * card.shape.w;
    if (card.light.w > 0.5) {
        float3 lit = texel.rgb * (1.0 - card.light.x);
        return float4(lit, texel.a) * fade;
    }
    float d = heroBoxDistance(q, size * 0.5, card.shape.y);
    float aa = max(fwidth(d), 0.0005);
    float mask = 1.0 - smoothstep(-aa, aa * 0.25, d);
    float3 colour = texel.rgb * (1.0 - card.light.x);
    float rimWidth = 1.2 * aa;
    float rim = smoothstep(-rimWidth * 2.0, -rimWidth, d) * card.light.z;
    colour = mix(colour, float3(1.0), rim * 0.22);
    float band = (uv.x + (1.0 - uv.y) * 0.35) / 1.35;
    float gloss = exp(-pow((band - card.light.y) / 0.16, 2.0));
    float core = exp(-pow((band - card.light.y) / 0.045, 2.0));
    colour += (gloss * 0.13 + core * 0.08) * step(-0.75, card.light.y);
    colour = min(colour, float3(1.0));
    float alpha = mask * fade;
    return float4(colour * alpha, alpha);
}

fragment float4 hero_shadow_fragment(
    HeroCardVaryings in [[stage_in]],
    constant HeroUniforms &u [[buffer(0)]],
    constant HeroCard &card [[buffer(1)]],
    texture2d<float> picture [[texture(0)]],
    sampler pictureSampler [[sampler(0)]]
) {
    float2 size = float2(card.shape.x, 1.0);
    float2 local = in.local - card.shadow.xy / size;
    float fade = heroEdgeFade(in.position.xy / u.viewport.xy, u) * card.shape.w * card.shadow.w;
    float shade;
    if (card.light.w > 0.5) {
        float2 uv = float2(local.x + 0.5, 0.5 - local.y);
        float inside = step(0.0, uv.x) * step(uv.x, 1.0) * step(0.0, uv.y) * step(uv.y, 1.0);
        shade = picture.sample(pictureSampler, clamp(uv, 0.0, 1.0), bias(4.0)).a * inside * 0.8;
    } else {
        float d = heroBoxDistance(local * size, size * 0.5, card.shape.y);
        float soft = max(card.shadow.z, 0.001);
        shade = 1.0 - smoothstep(-soft, soft * 1.6, d);
        shade *= shade;
    }
    float alpha = clamp(shade * fade, 0.0, 1.0);
    return float4(0.0, 0.0, 0.0, alpha);
}
