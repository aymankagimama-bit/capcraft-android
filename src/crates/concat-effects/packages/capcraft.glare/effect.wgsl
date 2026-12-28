struct Params { strength: f32 }

// How far the amber has flooded the picture, at each of seventeen steps
// through the cut: a quick rise, full at the middle, then a ragged fall
// with a flicker or two, and an end that is cut off rather than faded.
fn amber(u: f32) -> f32 {
    var k = array<f32, 17>(
        0.08, 0.22, 0.39, 0.58, 0.78, 0.83, 0.89, 0.99, 1.0,
        1.0, 0.98, 0.87, 0.74, 0.57, 0.64, 0.71, 0.54,
    );
    let x = clamp(u, 0.0, 1.0) * 16.0;
    let i = min(i32(floor(x)), 15);
    return mix(k[i], k[i + 1], x - f32(i));
}

// How much of it has burned through to white: only the few frames at the
// middle, where the shots change over.
fn white_hot(u: f32) -> f32 {
    var k = array<f32, 17>(
        0.0, 0.0, 0.0, 0.0, 0.0, 0.01, 0.06, 0.53, 1.0,
        0.84, 0.33, 0.08, 0.01, 0.0, 0.05, 0.07, 0.0,
    );
    let x = clamp(u, 0.0, 1.0) * 16.0;
    let i = min(i32(floor(x)), 15);
    return mix(k[i], k[i + 1], x - f32(i));
}

// The light is laid on in the display encoding it was drawn in. The
// outgoing shot is under it until the white peak hides the change, and the
// incoming one is under it after.
fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    let u = clamp(progress, 0.0, 1.0);
    let base = select(from_at(uv), to_at(uv), u >= 0.5);
    let strength = params.strength * 0.01;
    // The glare is not even: it drifts across the frame as it burns.
    let drift = 1.0 + 0.12 * sin(6.2831853 * (uv.x * 0.5 + uv.y * 0.2) - u * 9.0);
    let a = clamp(amber(u) * strength * drift, 0.0, 1.0);
    let w = clamp(white_hot(u) * strength, 0.0, 1.0);
    let orange = vec3<f32>(0.95, 0.63, 0.03);
    let cream = vec3<f32>(1.0, 0.97, 0.82);
    var d = to_display(base.rgb);
    d = mix(d, orange, a);
    d = mix(d, cream, w);
    return vec4<f32>(from_display(d), base.a);
}
