struct Params { width: f32, shine: f32, tint: vec4<f32> }

// A chrome ring round any overlay's own alpha: the shape dilated outward
// at one radius, at twenty-four angles, the same spread the text outline
// uses, and the band it adds painted with a fixed run of grey stops - dark,
// bright, mid, brightest, dark again - read down the frame and tinted by
// the chosen colour, the way a polished rim reflects a plain sky overhead.
// `shine` slides the stops down the frame, moving the brightest band.

/// The ring's coverage, dilated out to `r` layer pixels.
fn dilate(uv: vec2<f32>, r: f32, px: vec2<f32>) -> f32 {
    var spread = textureSampleLevel(source, source_sampler, uv, 0.0).a;
    for (var k = 0; k < 24; k = k + 1) {
        let a = f32(k) * 6.2831853 / 24.0;
        let at = uv + vec2<f32>(cos(a), sin(a)) * r * px;
        spread = max(spread, textureSampleLevel(source, source_sampler, at, 0.0).a);
    }
    return spread;
}

/// The metal's grey at `v`, 0..1 down the frame: dark, a bright band, mid
/// grey, the brightest band, dark again.
fn chrome(v: f32) -> f32 {
    var stops = array<f32, 5>(0.22, 0.82, 0.38, 1.0, 0.18);
    let x = fract(v) * 4.0;
    let i = min(i32(floor(x)), 3);
    return mix(stops[i], stops[i + 1], x - f32(i));
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let r = (params.width / 100.0) * 0.07 * frame.size.y;
    if (r < 0.5) {
        return c;
    }
    let px = vec2<f32>(1.0) / frame.size;
    let ring = clamp(dilate(uv, r, px) - c.a, 0.0, 1.0);
    let grey = chrome(uv.y - params.shine / 100.0);
    let metal = grey * params.tint.rgb;
    let a = ring * params.tint.a;
    let out_a = c.a + a * (1.0 - c.a);
    let rgb = (c.rgb * c.a + metal * a * (1.0 - c.a)) / max(out_a, 1e-6);
    return vec4<f32>(rgb, out_a);
}
