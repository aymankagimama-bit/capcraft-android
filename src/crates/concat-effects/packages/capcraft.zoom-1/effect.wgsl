struct Params { span: f32, zoom: f32, blur: f32 }

// The clip comes in from a deep zoom into its middle. The size starts at
// one and the zoom over it, and gives way on an ease-out cubic - fast
// first, a long soft landing - which is the curve the reference's line
// spacing follows, frame by frame. The streaks are the same zoom taken a
// little either side of it along the way, drawn out most while the rush is
// fastest and gone when it has settled.
fn effect(uv: vec2<f32>) -> vec4<f32> {
    let u = clamp(frame.clip_time / max(params.span, 0.05), 0.0, 1.0);
    let rest = 1.0 - u;
    let e = rest * rest * rest;
    let size = 1.0 + params.zoom * 0.01 * e;
    let spread = params.blur * 0.01 * 0.5 * e;
    var c = vec4<f32>(0.0);
    for (var i = 0; i < 12; i = i + 1) {
        let k = f32(i) / 11.0 - 0.5;
        let s = size * (1.0 + spread * k);
        c = c + sample((uv - vec2<f32>(0.5)) / s + vec2<f32>(0.5));
    }
    return c / 12.0;
}
