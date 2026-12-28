struct Params { core: f32, glow: f32, color: vec4<f32> }

// A neon line round any overlay's own edge: the shape's coverage dilated
// outward, unblurred, at twenty-four angles for a crisp ring - the text
// outline's own technique - laid over a soft halo, the coverage blurred by
// a Gaussian along the rows in `across` and down the columns in `down`,
// the text glow's own technique. Both in the chosen colour, the glow at
// three fifths strength so the sharp line still reads as the brightest
// part of it.

/// How far the blur's taps reach, in sigmas.
const REACH: f32 = 3.0;

/// The glow's sigma in the layer's pixels: a twentieth of a percent of the
/// frame's height when narrow, to one and a half percent.
fn sigma() -> f32 {
    return max((0.0005 + params.glow / 100.0 * 0.015) * frame.size.y, 0.5);
}

/// The Gaussian's weight `d` pixels from its centre.
fn weight(d: f32, s: f32) -> f32 {
    return exp(-d * d / (2.0 * s * s));
}

/// The layer's coverage weighed along its row about `uv`.
fn across(uv: vec2<f32>) -> vec4<f32> {
    let s = sigma();
    let px = 1.0 / frame.size.x;
    let pairs = i32(ceil(REACH * s / 2.0)) + 1;
    var sum = textureSampleLevel(source, source_sampler, uv, 0.0).a;
    var total = 1.0;
    for (var i = 0; i < pairs; i++) {
        let a = f32(2 * i + 1);
        let wa = weight(a, s);
        let wb = weight(a + 1.0, s);
        let w = wa + wb;
        let at = (a + wb / w) * px;
        sum += (textureSampleLevel(source, source_sampler, uv + vec2<f32>(at, 0.0), 0.0).a
            + textureSampleLevel(source, source_sampler, uv - vec2<f32>(at, 0.0), 0.0).a) * w;
        total += 2.0 * w;
    }
    let a = sum / total;
    return vec4<f32>(a, a, a, 1.0);
}

/// `across` weighed down its column about `uv`.
fn down(uv: vec2<f32>) -> vec4<f32> {
    let s = sigma();
    let px = 1.0 / frame.size.y;
    let pairs = i32(ceil(REACH * s / 2.0)) + 1;
    var sum = across_at(uv).r;
    var total = 1.0;
    for (var i = 0; i < pairs; i++) {
        let a = f32(2 * i + 1);
        let wa = weight(a, s);
        let wb = weight(a + 1.0, s);
        let w = wa + wb;
        let at = (a + wb / w) * px;
        sum += (across_at(uv + vec2<f32>(0.0, at)).r + across_at(uv - vec2<f32>(0.0, at)).r) * w;
        total += 2.0 * w;
    }
    let a = sum / total;
    return vec4<f32>(a, a, a, 1.0);
}

/// The line's own coverage, dilated out to `r` layer pixels, unblurred.
fn dilate(uv: vec2<f32>, r: f32, px: vec2<f32>) -> f32 {
    var spread = textureSampleLevel(source, source_sampler, uv, 0.0).a;
    for (var k = 0; k < 24; k = k + 1) {
        let a = f32(k) * 6.2831853 / 24.0;
        let at = uv + vec2<f32>(cos(a), sin(a)) * r * px;
        spread = max(spread, textureSampleLevel(source, source_sampler, at, 0.0).a);
    }
    return spread;
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let px = vec2<f32>(1.0) / frame.size;
    let r = (params.core / 100.0) * 0.04 * frame.size.y;
    var crisp = c.a;
    if (r >= 0.5) {
        crisp = dilate(uv, r, px);
    }
    let line = clamp(crisp - c.a, 0.0, 1.0);
    let halo = clamp(down_at(uv).r - c.a, 0.0, 1.0) * 0.6;
    let glow = clamp(max(line, halo), 0.0, 1.0) * params.color.a;
    let a = c.a + glow * (1.0 - c.a);
    let rgb = (c.rgb * c.a + params.color.rgb * glow * (1.0 - c.a)) / max(a, 1e-6);
    return vec4<f32>(rgb, a);
}
