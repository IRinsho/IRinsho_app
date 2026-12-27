// SDR to HDR Perceptual Punch Shader (Zero-Dimming, Bright Highlight Expansion) for libmpv
//!HOOK MAIN
//!BIND HOOKED
//!DESC SDR-to-HDR (Luminous Highlight Expansion + Crisp Contrast)

#define MID_LIFT 0.08
#define HIGHLIGHT_BOOST 0.34
#define SHADOW_CLARITY 0.04
#define GAMUT_SAT 1.15

float luma(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec4 hook() {
    vec4 center = HOOKED_tex(HOOKED_pos);
    vec3 c = clamp(center.rgb, 0.0, 1.0);
    float y = luma(c);

    // 1. Keep shadows clear (never crush or dim dark scenes)
    float shadowMask = 1.0 - smoothstep(0.02, 0.32, y);
    vec3 boosted = c + vec3(shadowMask * SHADOW_CLARITY * smoothstep(0.0, 0.08, y));

    // 2. Lift midtones slightly for perceived HDR brightness on mobile screens
    float midMask = sin(clamp(y, 0.0, 1.0) * 3.14159265);
    boosted *= (1.0 + midMask * MID_LIFT);

    // 3. Strong specular highlight expansion (lights, sky, effects pop brightly)
    float hiMask = smoothstep(0.50, 0.98, y);
    boosted *= (1.0 + hiMask * HIGHLIGHT_BOOST);

    // 4. Gentle HDR vibrancy expansion (natural skin tones preserved)
    float yOut = luma(boosted);
    boosted = mix(vec3(yOut), boosted, GAMUT_SAT);

    // 5. Soft highlight roll-off near 1.0 to avoid harsh white clipping
    boosted = boosted / (vec3(1.0) + max(boosted - vec3(0.95), 0.0) * 0.25);

    return vec4(clamp(boosted, 0.0, 1.0), center.a);
}
