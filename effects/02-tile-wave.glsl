// name: Tile Wave
// The picture splits into tiles that flip in a diagonal wave.
vec3 effect() {
    vec2 n = vec2(floor(9. * asp + .5), 9.), id = floor(uv * n), p = fract(uv * n) - .5;
    float k = clamp((mod(t, 8.) - (id.x + id.y) * 4.4 / (n.x + n.y - 2.)) / 1.3, 0., 1.);
    k = k * k * (3. - 2. * k);
    float a = k * 6.28318, c = cos(a), s = sin(a);
    float den = c - p.x * s * .7;
    den = abs(den) < .001 ? .001 : den;
    float u = p.x / den, v = p.y * (1. + u * s * .7);
    float busy = sin(k * 3.14159);
    float gap = .5 - busy * .025;
    if (abs(u) > gap || abs(v) > gap) return vec3(.01, 0., .04);
    vec3 col = texture2D(img, (id + .5 + vec2(u, v)) / n).rgb;
    if (c < 0.) col = col.brg * 1.25; // back of the tile: shifted colours
    col *= .35 + .65 * abs(c);
    float rim = smoothstep(.43, .5, max(abs(u), abs(v)));
    return col + vec3(.5, .25, 1.) * rim * busy * .9;
}
