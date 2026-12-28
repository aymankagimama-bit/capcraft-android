struct Params { width: f32, strength: f32, highlight: vec4<f32>, shadow: vec4<f32> }

// A beveled, 3D-looking edge round any overlay: the layer's own alpha
// dilated outward at two radii - a near ring, close to the shape, and a
// far ring, further out - read at twenty-four angles on each, the same
// way the text outline spreads its line. The near ring is laid in the
// highlight colour, the far ring in the shadow colour, under it, so the
// edge reads as a raised rim catching the light on one band and falling
// into shade on the next.

/// One ring's coverage, dilated out to `r` layer pixels.
fn dilate(uv: vec2<f32>, r: f32, px: vec2<f32>) -> f32 {
    var spread = textureSampleLevel(source, source_sampler, uv, 0.0).a;
    for (var k = 0; k < 24; k = k + 1) {
        let a = f32(k) * 6.2831853 / 24.0;
        let at = uv + vec2<f32>(cos(a), sin(a)) * r * px;
        spread = max(spread, textureSampleLevel(source, source_sampler, at, 0.0).a);
    }
    return spread;
}

/// `top` laid over `base`, both already weighed by their own alpha.
fn over(base_rgb: vec3<f32>, base_a: f32, top_rgb: vec3<f32>, top_a: f32) -> vec4<f32> {
    let a = top_a + base_a * (1.0 - top_a);
    let rgb = (top_rgb * top_a + base_rgb * base_a * (1.0 - top_a)) / max(a, 1e-6);
    return vec4<f32>(rgb, a);
}

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let r = (params.width / 100.0) * 0.08 * frame.size.y;
    if (r < 0.5) {
        return c;
    }
    let px = vec2<f32>(1.0) / frame.size;
    let s = params.strength / 100.0;
    let far = clamp(dilate(uv, r, px), 0.0, 1.0) * params.shadow.a * s;
    let near = clamp(dilate(uv, r * 0.5, px), 0.0, 1.0) * params.highlight.a * s;
    var base = over(vec3<f32>(0.0), 0.0, params.shadow.rgb, far);
    base = over(base.rgb, base.a, params.highlight.rgb, near);
    return over(base.rgb, base.a, c.rgb, c.a);
}
