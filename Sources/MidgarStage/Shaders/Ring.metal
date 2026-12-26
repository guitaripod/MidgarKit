#include <metal_stdlib>
using namespace metal;

constant float TAU = 6.28318530718;

/// What one frame of the ring is drawn from. `MidgarRingUniforms` in Swift has the same layout.
struct RingUniforms {
    float4 palette[8];
    float2 size;
    float time;
    float strands;
    float beat;
    float hairs;
    float segments;
    float lift;
    float fade;
    float3 spare;
};

static float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
static float wrap(float x) { return x - floor(x); }
static float square(float x) { return x * x; }

/// A light with a long tail behind it and a short soft rise ahead of it, continuous where the lap closes.
static float comet(float behind, float falloff) {
    return exp(-behind * falloff) + exp(-(1.0 - behind) * falloff * 9.0);
}

/// The colour of a strand; a strand still joining starts in the owner's colour, so nothing jumps.
static float3 tint(constant RingUniforms &u, int i) {
    float3 own = u.palette[0].rgb;
    return i == 0 ? own : mix(own, u.palette[i].rgb, clamp(u.strands - float(i), 0.0, 1.0));
}

static float3 seen(float3 p, float t) {
    float pitch = 1.02 + 0.10 * sin(TAU * t), roll = 0.16 * cos(TAU * t);
    float c = cos(pitch), s = sin(pitch), d = cos(roll), e = sin(roll);
    float3 q = float3(p.x, c * p.y - s * p.z, s * p.y + c * p.z);
    return float3(d * q.x - e * q.y, e * q.x + d * q.y, q.z);
}

static float3 centre(float along, float t) {
    float a = TAU * along;
    return float3(cos(a), 0.075 * sin(2.0 * a + TAU * t), sin(a));
}

static float tube(float along, float t) {
    return 0.235 * (1.0 + 0.24 * sin(TAU * (2.0 * along - t)) + 0.10 * sin(TAU * (3.0 * along + t)));
}

static float3 outward(float along, float around) {
    float a = TAU * along;
    return float3(cos(a), 0.0, sin(a)) * cos(around) + float3(0.0, 1.0, 0.0) * sin(around);
}

static float3 onRing(float along, float around, float radius, float t) {
    return centre(along, t) + outward(along, around) * radius;
}

static float4 project(float3 p, constant RingUniforms &u) {
    float3 v = seen(p, u.time);
    v.z += 3.55;
    float aspect = u.size.x / u.size.y, k = 2.55 * min(1.0, aspect) * 0.9;
    return float4(v.x * k / aspect, v.y * k + u.lift * v.z, (v.z - 1.8) / 3.5 * v.z, v.z);
}

struct RingHairOut { float4 position [[position]]; float3 colour; float across; };

vertex RingHairOut ring_hair_vertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant RingUniforms &u [[buffer(0)]]) {
    float t = u.time, index = float(iid);
    float family = floor(index / u.hairs), hair = index - family * u.hairs;
    float id = index + 1.0, q = (hair + 0.5) / u.hairs * 2.0 - 1.0;
    float along = float(vid / 2) / u.segments, side = float(vid & 1) * 2.0 - 1.0;
    float share = 1.0 / u.strands;
    float grown = family < 0.5 ? 1.0 : clamp(u.strands - family, 0.0, 1.0);
    float spread = 0.40 * share * TAU * (0.75 + 0.35 * sin(TAU * (along * 2.0 + t) + family));
    float jitter = hash(id) * TAU;
    float4 ends[2];
    for (int i = 0; i < 2; i++) {
        float w = along + float(i) / u.segments * 0.5;
        float around = TAU * (family * share + 3.0 * w - t) + q * spread + 0.10 * sin(TAU * (4.0 * w + t) + jitter);
        float radius = tube(w, t) * (1.0 + 0.16 * sin(TAU * (3.0 * w - 2.0 * t) + jitter) * (0.35 + abs(q)) + 0.10 * (hash(id + 9.0) - 0.5));
        ends[i] = project(onRing(w, around, mix(0.02, radius, smoothstep(0.0, 1.0, grown)), t), u);
    }
    float4 a = ends[0], b = ends[1];
    float2 d = normalize((b.xy / b.w - a.xy / a.w) * u.size + 1e-6);
    float focus = abs(a.w - 3.0), px = u.size.y / 900.0;
    float width = (1.05 + 2.6 * focus * focus) * px * (1.0 + 0.5 * step(0.93, hash(id + 3.0)));
    a.xy += float2(-d.y, d.x) * side * width * 2.0 / u.size * a.w;

    float near = clamp((4.6 - a.w) / 2.1, 0.0, 1.0), phase = hash(id + 5.0);
    float mine = wrap(t * (1.0 + floor(phase * 2.0)) + phase - along), back = wrap(along + t - hash(id + 7.0));
    float lead = wrap(t - along);
    float run = comet(mine, 15.0) * 1.25 + comet(back, 34.0) * 0.8
        + (comet(lead, 8.0) * 3.2 + comet(lead, 34.0) * 9.0) * exp(-q * q * (2.0 + u.strands * 0.9));
    float home = exp(-square((wrap(t + 0.5) - 0.5) * 8.0)) * exp(-square((wrap(along + 0.5) - 0.5) * 6.0)) * 1.1;
    float3 c = tint(u, int(family)), hot = mix(c, float3(1.0), 0.42);
    float e = (0.10 + 0.34 * near * near) * (0.35 + 0.65 * (1.0 - q * q)) / (1.0 + 1.3 * focus * focus);
    float3 running = mix(mix(c, hot, clamp(run * 0.3, 0.0, 1.0)), float3(1.0), clamp(run * 0.1 - 0.35, 0.0, 0.8));

    RingHairOut o;
    o.position = a;
    o.across = side;
    o.colour = (c * e * (0.8 + 0.5 * hash(id + 2.0)) + running * run * e * 1.35 + hot * home * e)
        * smoothstep(0.0, 0.5, grown) * (1.0 + u.beat * 1.6) * sqrt(5.0 / (u.strands + 1.5));
    return o;
}

fragment float4 ring_hair_fragment(RingHairOut in [[stage_in]]) {
    float a = 1.0 - in.across * in.across;
    return float4(in.colour * a * a, 1.0);
}

struct RingCoreOut { float4 position [[position]]; float3 normal; float3 place; float along; };

vertex RingCoreOut ring_core_vertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant RingUniforms &u [[buffer(0)]]) {
    float along = float(vid / 2) / 140.0, around = TAU * float(iid + (vid & 1)) / 28.0;
    float3 p = onRing(along, around, tube(along, u.time) * 0.80, u.time);
    RingCoreOut o;
    o.position = project(p, u);
    o.normal = seen(outward(along, around), u.time);
    o.place = seen(p, u.time) + float3(0.0, 0.0, 3.55);
    o.along = along;
    return o;
}

static float3 ramp(constant RingUniforms &u, float x) {
    float f = wrap(x) * u.strands;
    int i = int(f), j = float(i) + 1.0 >= u.strands ? 0 : i + 1;
    return mix(tint(u, i), tint(u, j), smoothstep(0.2, 0.8, fract(f) / min(1.0, u.strands - float(i))));
}

/// Dark glass: almost nothing facing the viewer, the strands' colours at the rim, two small glints.
fragment float4 ring_core_fragment(RingCoreOut in [[stage_in]], constant RingUniforms &u [[buffer(0)]]) {
    float3 n = normalize(in.normal), v = normalize(-in.place), r = reflect(-v, n);
    float facing = clamp(dot(n, v), 0.0, 1.0), rim = pow(1.0 - facing, 3.2);
    float band = smoothstep(0.55, 1.0, sin(r.y * 3.4 + r.x * 1.7 + 1.2) * 0.5 + 0.5);
    float glint = pow(clamp(dot(r, normalize(float3(-0.4, 0.8, -0.55))), 0.0, 1.0), 150.0);
    float3 c = ramp(u, in.along + facing * 0.35) * rim * 0.30 + ramp(u, in.along + 0.3) * band * 0.022
        + float3(0.75, 0.85, 1.0) * glint * 0.5
        + mix(u.palette[0].rgb, float3(1.0), 0.25) * comet(wrap(u.time - in.along), 11.0) * (0.05 + rim) * 0.42;
    return float4(c * (1.0 + u.beat * 0.8) + float3(0.001, 0.0015, 0.004), 1.0);
}

struct RingMoteOut { float4 position [[position]]; float size [[point_size]]; float3 colour; };

vertex RingMoteOut ring_mote_vertex(uint vid [[vertex_id]], constant RingUniforms &u [[buffer(0)]]) {
    float id = float(vid) + 11.0, t = u.time, way = hash(id) > 0.5 ? 1.0 : -1.0;
    float along = hash(id + 1.0) + t * way * (hash(id + 2.0) > 0.8 ? 2.0 : 1.0);
    float around = TAU * (hash(id + 3.0) + t * way), radius = 0.30 + 0.75 * pow(hash(id + 4.0), 1.7);
    RingMoteOut o;
    o.position = project(onRing(along, around, radius, t), u);
    float focus = abs(o.position.w - 3.0);
    float twinkle = 0.55 + 0.45 * sin(TAU * (t * (2.0 + floor(hash(id + 6.0) * 3.0)) + hash(id + 5.0)));
    o.size = (1.6 + 7.0 * focus * focus * hash(id + 8.0) + 1.6 * hash(id + 7.0)) * u.size.y / 900.0;
    o.colour = mix(tint(u, int(hash(id + 9.0) * 8.0)), float3(1.0), 0.35) * twinkle * 0.55 / (1.0 + 5.0 * focus * focus);
    return o;
}

fragment float4 ring_mote_fragment(RingMoteOut in [[stage_in]], float2 at [[point_coord]]) {
    float2 p = at * 2.0 - 1.0;
    return float4(in.colour * smoothstep(1.0, 0.1, dot(p, p)), 1.0);
}

struct RingScreenOut { float4 position [[position]]; float2 uv; };

vertex RingScreenOut ring_screen_vertex(uint vid [[vertex_id]]) {
    float2 p = float2(float((vid << 1) & 2), float(vid & 2));
    RingScreenOut o;
    o.position = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

constexpr sampler smooth(filter::linear, address::clamp_to_edge);

fragment float4 ring_blur_fragment(RingScreenOut in [[stage_in]], texture2d<float> source [[texture(0)]], constant float3 &step [[buffer(0)]]) {
    float3 sum = 0.0;
    float weight = 0.0;
    for (int i = -6; i <= 6; i++) {
        float g = exp(-float(i * i) / 14.0);
        sum += max(source.sample(smooth, in.uv + step.xy * float(i)).rgb - step.z, 0.0) * g;
        weight += g;
    }
    return float4(sum / weight, 1.0);
}

static float3 aces(float3 x) { return clamp((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0.0, 1.0); }

/// Film curve on the brightest channel, so a strand that glows keeps its app's colour until it is truly white hot.
static float3 tone(float3 x) {
    x *= 0.92;
    float m = max(max(x.r, x.g), max(x.b, 1e-4)), k = aces(float3(m)).r;
    return mix(aces(x), mix(x / m * k, float3(k), smoothstep(2.2, 12.0, m) * 0.9), 0.68);
}

/// The ring over whatever lies behind the view: light with an alpha of its own, faded before it meets the view's edge.
fragment float4 ring_screen_fragment(RingScreenOut in [[stage_in]], constant RingUniforms &u [[buffer(0)]], texture2d<float> scene [[texture(0)]],
                                     texture2d<float> glow [[texture(1)]], texture2d<float> haze [[texture(2)]]) {
    float aspect = u.size.x / u.size.y;
    float r = length((in.uv - 0.5) * float2(aspect, 1.0) * float2(1.0, 1.45));
    float3 c = u.palette[0].rgb * 0.008 * exp(-square((r - 0.32) * 4.2));
    c += scene.sample(smooth, in.uv).rgb + glow.sample(smooth, in.uv).rgb * 0.62 + haze.sample(smooth, in.uv).rgb * 0.62;
    c = pow(tone(c * 1.5 * u.fade), float3(1.0 / 2.2));
    float2 edge = smoothstep(0.0, float2(0.10 / max(aspect, 1.0), 0.10 * min(aspect, 1.0)), min(in.uv, 1.0 - in.uv));
    c *= edge.x * edge.y;
    float grain = fract(sin(dot(in.position.xy, float2(12.9898, 78.233))) * 43758.5453) - 0.5;
    c = max(c + grain / 255.0 * 1.6, 0.0);
    return float4(c, clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0));
}
