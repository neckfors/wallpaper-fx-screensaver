// name: Rain Pool
// Raindrops ripple the wallpaper like water.
vec3 effect() {
    vec2 off = vec2(0);
    float light = 0.;
    for (int i = 0; i < 16; i++) {
        float fi = float(i), run = t * (.22 + .1 * hash(fi)) + hash(fi * 7.), n = floor(run), age = fract(run);
        vec2 c = vec2(hash(fi + n * 13.1), hash(fi * 3.7 + n * 5.3));
        vec2 d = (uv - c) * vec2(asp, 1.);
        float r = length(d), x = r - age * .42;
        float w = sin(x * 110.) * exp(-abs(x) * 38.) * pow(1. - age, 2.);
        off += d / (r + .001) * w;
        light += w * (-d.y / (r + .001));
    }
    off += .12 * vec2(sin(uv.y * 18. + t * 1.1), cos(uv.x * 14. + t * .9));
    return texture2D(img, uv + off * .016).rgb + max(light, 0.) * .28;
}
