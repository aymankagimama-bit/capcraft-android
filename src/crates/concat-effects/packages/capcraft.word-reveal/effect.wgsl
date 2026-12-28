struct Params { color: vec4<f32>, span: f32, karaoke: f32, c1: vec4<f32>, c2: vec4<f32>, c3: vec4<f32>, speed: f32, soft: f32, tint: f32, spread: f32, plate: vec4<f32> }

// A title's words, one after another. The painter gives every pixel of a
// word its place in the reading order, 0 for the first word to 1 for the
// last (and 0 off the words, so a plate or anything that is not a title is
// there from the start); the words reached so far are those whose place is
// no later than how far through the span the clip is, the last of them
// reached a little before the span ends so it is seen. Reached words show
// (or, karaoke, take the colour: its hue at the word's own lightness, so
// a dark outline stays dark), the rest are hidden (or as they were).

fn effect(uv: vec2<f32>) -> vec4<f32> {
    let c = sample(uv);
    let t = clamp(frame.clip_time / max(params.span, 0.05), 0.0, 1.0) * 1.15;
    let order = reveal_order(uv);
    if (params.karaoke > 1.5) {
        // M2R: each word fades in softly, its light parts in a moving
        // cyan, blue and magenta gradient; dark outlines stay as they were.
        let seen = smoothstep(-max(params.soft, 0.01), 0.0, t - order);
        let x = abs(fract(frame.clip_time * params.speed / 4.8 + uv.x * params.spread) * 2.0 - 1.0) * 2.0;
        let grad = select(mix(params.c2.rgb, params.c3.rgb, x - 1.0), mix(params.c1.rgb, params.c2.rgb, x), x < 1.0);
        // by the strongest channel, so red and blue words take it too
        let light = max(c.r, max(c.g, c.b));
        let off_plate = select(1.0, smoothstep(0.05, 0.2, distance(c.rgb, params.plate.rgb)), params.plate.a > 0.5);
        let weight = smoothstep(0.35, 0.6, light) * off_plate * params.tint;
        let tinted = mix(c.rgb, grad * light, weight);
        return vec4<f32>(tinted, c.a * seen);
    }
    let reached = order <= t + 1e-4;
    if (params.karaoke < 0.5) {
        return select(vec4<f32>(c.rgb, 0.0), c, reached);
    }
    let lit = params.color.rgb * clamp(luma(c.rgb) / max(luma(params.color.rgb), 0.05), 0.0, 4.0);
    let rgb = mix(c.rgb, lit, params.color.a);
    return select(c, vec4<f32>(rgb, c.a), reached);
}
