struct Params { blur: f32 }

// How far the pan has gone, 0..1, at `u` through the cut. Measured off the
// reference cut frame by frame: it leaves slowly, goes through the middle
// at its fastest, and the incoming shot then settles in a long tail.
fn travel(u: f32) -> f32 {
    var k = array<f32, 16>(
        0.0, 0.02, 0.065, 0.155, 0.35, 0.54, 0.71, 0.755,
        0.865, 0.93, 0.955, 0.97, 0.98, 0.99, 0.997, 1.0,
    );
    let x = clamp(u, 0.0, 1.0) * 15.0;
    let i = min(i32(floor(x)), 14);
    return mix(k[i], k[i + 1], x - f32(i));
}

// How fast it is going: the curve's slope, 2.9 at its steepest.
fn pace(u: f32) -> f32 {
    var k = array<f32, 16>(
        0.0, 0.02, 0.065, 0.155, 0.35, 0.54, 0.71, 0.755,
        0.865, 0.93, 0.955, 0.97, 0.98, 0.99, 0.997, 1.0,
    );
    let i = min(i32(floor(clamp(u, 0.0, 1.0) * 15.0)), 14);
    return (k[i + 1] - k[i]) * 15.0;
}

// The two shots sit side by side with a gap between them - the outgoing
// one first, the incoming one a width and a half further on - and the
// frame pans across the lot. While it crosses the gap the picture is the
// edge of one shot or the other smeared out, and the whole move is blurred
// along its direction, most at its fastest.
const GAP: f32 = 0.55;

fn transition(uv: vec2<f32>, progress: f32) -> vec4<f32> {
    let reach = 1.0 + GAP;
    let shift = travel(progress) * reach;
    let spread = params.blur / 100.0 * 0.30 * clamp(pace(progress) / 2.9, 0.0, 1.0);
    var c = vec4<f32>(0.0);
    for (var i = 0; i < 9; i = i + 1) {
        let jitter = (f32(i) / 8.0 - 0.5) * spread;
        // The pictures travel left: the frame looks further along each time.
        let x = uv.x + shift + jitter;
        let outgoing = from_at(vec2<f32>(clamp(x, 0.0, 1.0), uv.y));
        let incoming = to_at(vec2<f32>(clamp(x - reach, 0.0, 1.0), uv.y));
        c = c + select(incoming, outgoing, x < 1.0 + GAP * 0.5);
    }
    return c / 9.0;
}
