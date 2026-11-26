// name: Black Hole
// A wandering black hole bends and swallows the light.
vec3 effect() {
    vec2 scale = vec2(asp, 1.);
    vec2 c = vec2(.5 + .3 * sin(t * .23), .45 + .22 * sin(t * .37));
    vec2 d = (uv - c) * scale;
    float r = length(d), R = .095;
    float bend = R * R * 1.9 / max(r, .001), tw = .09 / (r * r * 14. + .25);
    float cs = cos(tw), sn = sin(tw);
    vec2 e = mat2(cs, sn, -sn, cs) * (d * (1. - bend / max(r, .001)));
    vec2 q = 1. - abs(mod(c + e / scale, 2.) - 1.);
    vec3 col = texture2D(img, q).rgb * smoothstep(R, R * 1.25, r);
    float ang = atan(d.y, d.x), flick = .75 + .25 * sin(ang * 3. - t * 2.5 + r * 60.);
    col += vec3(1., .6, .9) * exp(-abs(r - R * 1.12) * 130.) * flick;
    col += vec3(.45, .3, 1.) * exp(-abs(r - R * 1.5) * 28.) * .35 * flick;
    return col;
}
