// Starry night for Windows Terminal: stars, black hole, neutron star, Moon, Mars, comets
Texture2D shaderTexture;
SamplerState samplerState;

cbuffer PixelShaderSettings
{
    float time;
    float scale;
    float2 resolution;
    float4 background;
};

// Tune here (seconds).
// One shared timetable for the big scenes, so they never pile up.
// 20 = great battle, 0-6 = show acts, 10 = hole eats Mars, 11 = hole, 12 = Moon, 13 = Mars, 14 = neutron star.
static const float GAP = 8.0;  // quiet seconds after each scene
static const int SCENES = 15;
static const int ORDER[15] = { 20, 10, 0, 12, 1, 14, 2, 11, 3, 13, 4, 12, 5, 14, 6 };
static const float LASTS[15] = { 30, 40, 18, 25, 18, 24, 18, 40, 18, 25, 18, 25, 18, 24, 18 };
static int scene = -1;     // what is playing now, -1 = quiet
static float sceneTime = 0.0;

void pickScene()
{
    float total = 0.0;
    [loop] for (int i = 0; i < SCENES; i++)
        total += LASTS[i] + GAP;
    float left = fmod(time, total);
    scene = -1;
    sceneTime = 0.0;
    [loop] for (int j = 0; j < SCENES; j++)
    {
        float span = LASTS[j] + GAP;
        if (left >= 0.0 && left < span && left < LASTS[j])
        {
            scene = ORDER[j];
            sceneTime = left;
        }
        left -= span;
    }
}

static const float COMET_EVERY = 13.0;
static const float COMET_FLIGHT = 2.2;
static const float HOLE_CROSS = 40.0;

float2 hash2(float2 p)
{
    float3 q = frac(float3(p.xyx) * float3(0.1031, 0.1030, 0.0973));
    q += dot(q, q.yzx + 33.33);
    return frac((q.xx + q.yz) * q.zy);
}

// Brightness of one star. rays = ray length in pixels (0 = plain dot).
float shape(float2 d, float size, float rays)
{
    float len = length(d);
    if (rays == 0.0)
        return 1.0 - smoothstep(size * 0.3, size, len);

    if (len > max(rays, size * 5.0))
        return 0.0;
    float core = 1.0 - smoothstep(size * 0.4, size, len);
    float halo = exp(-len * len / (size * size * 5.0)) * 0.45;
    float2 a = abs(d);
    // Long thin cross, plus a short faint diagonal one.
    float cross1 = max(pow(saturate(1.0 - a.x / rays), 2.0) * (1.0 - smoothstep(0.3, 1.2, a.y)),
                       pow(saturate(1.0 - a.y / rays), 2.0) * (1.0 - smoothstep(0.3, 1.2, a.x)));
    float2 g = abs(float2(d.x + d.y, d.x - d.y)) * 0.7071;
    float diagLen = rays * 0.45;
    float cross2 = max(pow(saturate(1.0 - g.x / diagLen), 2.0) * (1.0 - smoothstep(0.2, 1.0, g.y)),
                       pow(saturate(1.0 - g.y / diagLen), 2.0) * (1.0 - smoothstep(0.2, 1.0, g.x)));
    return saturate(core + halo + cross1 + cross2 * 0.5);
}

// At most one star per grid cell, twinkling at its own pace.
float3 stars(float2 p, float cell, float radius, float density, float seed, float rays)
{
    float2 id = floor(p / cell);
    if (hash2(id + seed + 17.0).x > density)
        return float3(0, 0, 0);
    float2 r = hash2(id + seed);
    float2 d = p - (id + 0.25 + 0.5 * r) * cell;
    float size = radius * (0.7 + 0.5 * r.y);
    float light = shape(d, size, rays * (0.6 + 0.6 * r.x));
    float twinkle = 0.75 + 0.25 * sin(time * (0.8 + 2.5 * r.x) + r.y * 40.0);
    float3 tint = lerp(float3(0.70, 0.80, 1.0), float3(1.0, 0.90, 0.72), hash2(id + seed + 5.0).y);
    return tint * light * twinkle;
}

float holeRadius(float2 res) { return clamp(res.y * 0.085, 24.0, 70.0); }

// Every other black hole pass, it meets Mars and eats it.
bool feeding() { return scene == 10; }

float2 holeAt(float along, float2 res)
{
    float radius = holeRadius(res);
    return float2(lerp(-5.0 * radius, res.x + 5.0 * radius, along), res.y * 0.60);
}

// Black hole in the Interstellar style. Returns premultiplied colour and coverage.
float3 hot(float level)
{
    return lerp(float3(1.0, 0.45, 0.10), float3(1.0, 0.95, 0.82), saturate(level));
}

// Gas streaks orbiting the hole. Whole-number angle factors keep it seamless.
float swirl(float rad, float ang)
{
    return 0.72 + 0.28 * sin(rad * 11.0 + sin(ang * 3.0 - time * 1.7) * 2.0)
                       * sin(ang * 5.0 - time * 2.6 + rad * 4.0);
}

float4 blackHole(float2 p, float2 res)
{
    float radius = holeRadius(res);
    float along = sceneTime / HOLE_CROSS;
    if (scene != 10 && scene != 11)
        return float4(0, 0, 0, 0);
    float2 v = (p - holeAt(along, res)) / radius;
    float2 q = float2(v.x * 0.995 + v.y * 0.10, -v.x * 0.10 + v.y * 0.995);  // slight tilt
    float r = length(q);
    if (r > 5.0)
        return float4(0, 0, 0, 0);
    float ang = atan2(q.y, q.x);
    float doppler = 1.0 - 0.30 * q.x / max(r, 0.01);  // approaching side is brighter

    // Event horizon.
    float shadow = 1.0 - smoothstep(0.96, 1.04, r);
    float3 col = float3(0, 0, 0);
    float cover = shadow;

    // Light bent over and under the hole, plus the thin photon ring.
    float top = saturate(0.5 - q.y / max(r, 0.01) * 0.5);
    float arc = smoothstep(1.04, 1.16, r) * (1.0 - smoothstep(1.2, 1.35 + 0.55 * top, r));
    arc *= (0.30 + 0.70 * top) * swirl(r * 1.6, ang);
    float ring = exp(-pow((r - 1.06) * 22.0, 2.0));
    float glow = exp(-max(r - 1.0, 0.0) * 1.8) * 0.22 * (1.0 - shadow);
    float light = saturate(arc * doppler + ring * 0.9);
    col += hot(light * 1.1) * light + float3(1.0, 0.55, 0.2) * glow;
    cover = saturate(cover + light + glow);

    // Flat accretion disk: its near half passes in front of the hole.
    float2 flat = float2(q.x, q.y / 0.15);
    float rad = length(flat);
    float band = smoothstep(1.15, 1.5, rad) * (1.0 - smoothstep(2.2, 3.7, rad));
    if (q.y < 0.0)
        band *= 1.0 - shadow;
    float disk = saturate(band * swirl(rad * 1.3, atan2(flat.y, flat.x)) * doppler * 1.25);
    col = col * (1.0 - disk) + hot(1.5 - rad * 0.45) * disk;
    cover = saturate(cover * (1.0 - disk) + disk);
    return float4(col, cover);
}

// Spinning neutron star (pulsar) with two sweeping beams.
float3 neutron(float2 p, float2 res)
{
    float travel = sceneTime / 24.0;
    if (scene != 14)
        return float3(0, 0, 0);
    float2 d = p - float2(lerp(res.x + 110.0, -110.0, travel), res.y * 0.75);
    float len = length(d);
    if (len > 110.0)
        return float3(0, 0, 0);
    float spin = 0.9 + sin(time * 0.9) * 0.55;  // beam axis wobbles as it rotates
    float2 axis = float2(cos(spin), -sin(spin));
    float along = abs(dot(d, axis));
    float away = abs(d.x * axis.y - d.y * axis.x);
    float flash = 0.7 + 0.3 * sin(time * 7.0);

    float beam = saturate(1.0 - along / 95.0) * (1.0 - smoothstep(0.0, 2.0 + along * 0.10, away)) * flash;
    float core = 1.0 - smoothstep(4.0, 6.0, len);
    float halo = exp(-len * len / 260.0) * 0.6 * flash;
    // Rings of energy spreading outwards.
    float wave = pow(saturate(sin(len * 0.30 - time * 5.0)), 6.0) * exp(-len / 26.0) * 0.55;
    return float3(0.45, 0.70, 1.0) * (beam * 0.9 + halo + wave) + float3(1, 1, 1) * core;
}

// Mars' path around the hole while being captured, k from 0 to 1.
float2 spiral(float k, float reach)
{
    float ang = -0.6 + 9.0 * k * k + 1.2 * k;
    float dist = reach * pow(saturate(1.0 - k), 1.1);
    return float2(cos(ang), sin(ang) * 0.55) * dist;
}

float3 marsTone(float2 q)
{
    float patch = sin(q.x * 4.0 + sin(q.y * 3.0) * 2.0) * sin(q.y * 5.0 + q.x * 2.0);
    float3 tone = lerp(float3(0.86, 0.40, 0.20), float3(0.55, 0.22, 0.14), smoothstep(0.1, 0.6, patch));
    return lerp(tone, float3(0.95, 0.90, 0.86), smoothstep(0.74, 0.86, -q.y));  // ice cap
}

// The meal: approach, stretching, spiralling in, final flash.
float4 meal(float2 p, float2 res)
{
    if (!feeding())
        return float4(0, 0, 0, 0);
    float seconds = sceneTime;
    float radius = holeRadius(res);
    float reach = radius * 4.0;
    float2 hole = holeAt(seconds / HOLE_CROSS, res);
    float k = (seconds - 14.0) / 11.0;  // capture runs from second 14 to 25

    float3 col = float3(0, 0, 0);
    float cover = 0.0;
    float horizon = smoothstep(0.85 * radius, 1.35 * radius, length(p - hole));

    // Torn-off gas trailing along the same path.
    if (k > 0.1 && k < 1.6 && length(p - hole) < reach * 1.2)
    {
        float gas = 0.0;
        [loop] for (int i = 1; i <= 28; i++)
        {
            float past = k - i * 0.016;
            if (past > 0.0 && past < 1.0)
            {
                float2 d = p - (hole + spiral(past, reach));
                float size = 7.0 * (1.0 - past) + 2.5;
                gas += exp(-dot(d, d) / (size * size)) * (1.0 - i / 29.0) * saturate(past * 2.0);
            }
        }
        gas = saturate(gas * 0.8) * horizon;
        col = lerp(float3(0.95, 0.32, 0.10), float3(1.0, 0.85, 0.55), saturate(k - 0.2)) * gas;
        cover = gas;
    }

    // Mars itself.
    if (k < 1.0)
    {
        float2 pos = hole + spiral(saturate(k), reach);
        if (k < 0.0)
        {
            float2 grab = holeAt(14.0 / HOLE_CROSS, res) + spiral(0.0, reach);
            float2 from = float2(res.x + 60.0, grab.y - res.y * 0.12);
            pos = lerp(from, grab, saturate(seconds / 14.0));
        }
        float c = saturate(k);
        float2 pull = normalize(hole - pos);
        float2 d = p - pos;
        float size = 19.0 * (1.0 - 0.45 * c);
        float2 q = float2(dot(d, pull) / (1.0 + 3.5 * c * c),
                          dot(d, float2(-pull.y, pull.x)) / (1.0 - 0.6 * c)) / size;
        float dist = length(q);
        float body = (1.0 - smoothstep(0.88, 1.0, dist)) * horizon;
        float z = sqrt(saturate(1.0 - dist * dist));
        float3 tone = marsTone(d / size) * (0.4 + 0.6 * z);
        tone = lerp(tone, float3(1.0, 0.65, 0.30), c * c * 0.75);  // heating up
        col = col * (1.0 - body) + tone * body;
        cover = saturate(cover * (1.0 - body) + body);
    }

    // Swallowed: flash and an expanding shock ring.
    float after = k - 1.0;
    if (after > -0.15 && after < 0.45)
    {
        float len = length(p - hole);
        float flash = exp(-pow(after * 11.0, 2.0)) * exp(-pow((len - radius * 1.15) / (radius * 0.6), 2.0));
        float wave = step(0.0, after) * saturate(1.0 - after * 2.2)
                   * exp(-pow((len - radius * (1.1 + after * 9.0)) / 7.0, 2.0));
        float light = saturate(flash + wave * 0.8);
        col += float3(1.0, 0.90, 0.70) * light;
        cover = saturate(cover + light);
    }
    return float4(col, cover);
}

// Moon or Mars drifting across the upper part. Returns colour and coverage.
float4 planet(float2 p, float2 res)
{
    if (scene != 12 && scene != 13)
        return float4(0, 0, 0, 0);
    bool mars = scene == 13;
    float along = sceneTime / 25.0;
    float radius = mars ? 17.0 : 28.0;
    float2 center = float2(lerp(-3.0 * radius, res.x + 3.0 * radius, mars ? 1.0 - along : along),
                           res.y * 0.20 - sin(along * 3.14159) * res.y * 0.09 + radius);
    float2 q = (p - center) / radius;
    float dist = length(q);

    float3 tone;
    if (mars)
    {
        tone = marsTone(q);
    }
    else
    {
        tone = float3(0.90, 0.89, 0.82);
        float crater = min(min(length(q - float2(-0.35, -0.20)) / 0.28,
                               length(q - float2(0.30, 0.25)) / 0.22),
                           min(length(q - float2(0.05, -0.55)) / 0.14,
                               length(q - float2(-0.20, 0.48)) / 0.17));
        tone *= 0.76 + 0.24 * smoothstep(0.7, 1.1, crater);
    }
    // Light from the upper left.
    float z = sqrt(saturate(1.0 - dist * dist));
    tone *= 0.35 + 0.65 * saturate(dot(float3(q, z), normalize(float3(-0.5, -0.4, 0.75))));

    float disc = 1.0 - smoothstep(1.0 - 1.5 / radius, 1.0, dist);
    float glow = (1.0 - disc) * exp(-max(dist - 1.0, 0.0) * 3.0) * 0.28;
    float3 halo = mars ? float3(1.0, 0.45, 0.25) : float3(0.75, 0.80, 1.0);
    return float4(tone * disc + halo * glow, disc + glow);
}

// A comet streaking downwards with a fading tail.
float3 comet(float2 p, float2 res)
{
    float t = time + COMET_EVERY - 6.0;  // first one after 6 s
    float turn = floor(t / COMET_EVERY);
    float along = fmod(t, COMET_EVERY) / COMET_FLIGHT;
    if (along > 1.0)
        return float3(0, 0, 0);

    float2 r = hash2(float2(turn, 91.7));
    float side = r.y > 0.5 ? 1.0 : -1.0;
    float2 dir = normalize(float2(side, 0.62));
    float2 start = float2(res.x * (side > 0.0 ? 0.05 + 0.5 * r.x : 0.45 + 0.5 * r.x), -20.0);
    float2 head = start + dir * along * res.y * 1.25;

    float2 d = p - head;
    float back = -dot(d, dir);
    float away = abs(d.x * dir.y - d.y * dir.x);
    float k = saturate(back / 220.0);
    float tail = step(0.0, back) * (1.0 - k) * (1.0 - k)
               * (1.0 - smoothstep(0.0, 1.0 + 4.0 * (1.0 - k), away));
    float core = exp(-dot(d, d) / 14.0);
    float fade = 1.0 - smoothstep(0.75, 1.0, along);
    return (float3(0.55, 0.75, 1.0) * tail + float3(1, 1, 1) * core) * fade;
}

// ===== The show: one act at a time, ACT_LENGTH seconds each =====
static const float ACT_LENGTH = 18.0;

float4 over(float4 base, float3 tone, float a)
{
    a = saturate(a);
    return float4(base.rgb * (1.0 - a) + tone * a, base.a * (1.0 - a) + a);
}
float fill(float sd) { return 1.0 - smoothstep(-0.7, 0.7, sd); }
float disc(float2 p, float r) { return length(p) - r; }
float box(float2 p, float2 h, float r)
{
    float2 q = abs(p) - h + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float capsule(float2 p, float2 a, float2 b, float r)
{
    float2 pa = p - a, ba = b - a;
    return length(pa - ba * saturate(dot(pa, ba) / dot(ba, ba))) - r;
}
float2 turned(float2 p, float a) { return float2(p.x * cos(a) + p.y * sin(a), -p.x * sin(a) + p.y * cos(a)); }
float4 light(float3 c) { return float4(c, saturate(max(c.r, max(c.g, c.b)))); }

float4 saturnAct(float2 p, float2 res, float t)
{
    float2 at = float2(lerp(-90.0, res.x + 90.0, t / ACT_LENGTH), res.y * 0.34 + sin(t * 0.4) * 14.0);
    float2 q = turned(p - at, -0.38) / 28.0;
    float r = length(q);
    if (r > 2.6)
        return float4(0, 0, 0, 0);
    float4 c = float4(0, 0, 0, 0);
    float3 band = lerp(float3(0.90, 0.78, 0.52), float3(0.70, 0.55, 0.35), 0.5 + 0.5 * sin(q.y * 11.0 + sin(q.y * 4.0)));
    float z = sqrt(saturate(1.0 - r * r));
    c = over(c, band * (0.45 + 0.55 * z), 1.0 - smoothstep(0.96, 1.0, r));
    float e = length(float2(q.x, q.y / 0.27));
    float ring = smoothstep(1.30, 1.42, e) * (1.0 - smoothstep(2.20, 2.32, e));
    ring *= 1.0 - 0.85 * (1.0 - smoothstep(0.03, 0.08, abs(e - 1.88)));
    if (q.y < 0.0)
        ring *= smoothstep(0.96, 1.02, r);
    return over(c, float3(0.93, 0.85, 0.66) * (0.8 + 0.2 * sin(e * 30.0)), ring * 0.92);
}

float4 novaAct(float2 p, float2 res, float t)
{
    float2 d = p - res * float2(0.56, 0.36);
    float len = length(d);
    if (len > 330.0)
        return float4(0, 0, 0, 0);
    float ang = atan2(d.y, d.x);
    float fade = 1.0 - smoothstep(14.0, ACT_LENGTH, t);
    if (t < 6.0)
    {
        float grow = t / 6.0;
        float r = 3.0 + 20.0 * grow * grow + sin(t * (4.0 + t * 2.0)) * 2.0 * grow;
        float3 tone = lerp(float3(1.0, 0.55, 0.20), float3(1.0, 0.97, 0.92), grow * grow);
        return light(tone * saturate(fill(len - r) + exp(-max(len - r, 0.0) / (6.0 + 20.0 * grow)) * 0.6));
    }
    float a = t - 6.0;
    float shell = 24.0 + 130.0 * (1.0 - exp(-a * 0.28));
    float ragged = shell * (1.0 + 0.10 * sin(ang * 7.0 + 1.0) + 0.07 * sin(ang * 13.0 - 2.0) + 0.05 * sin(ang * 23.0));
    float edge = exp(-pow((len - ragged) / (6.0 + a * 2.0), 2.0));
    float cloud = saturate(1.0 - len / ragged) * (0.6 + 0.4 * sin(ang * 5.0 + len * 0.09 - a)) ;
    float3 col = float3(1.0, 0.45, 0.60) * edge + float3(0.25, 0.75, 0.85) * cloud * 1.1;
    col += float3(1.0, 0.95, 0.85) * (exp(-a * 2.2) * exp(-len * len / 9000.0) * 1.6 + exp(-len * len / 14.0));
    return light(col * fade);
}

float4 astronautAct(float2 p, float2 res, float t)
{
    float2 at = float2(lerp(res.x + 70.0, -130.0, t / ACT_LENGTH), res.y * 0.45 + sin(t * 0.7) * 28.0);
    float2 q = turned(p - at, t * 0.45) / 1.25;
    float4 c = float4(0, 0, 0, 0);
    if (length(p - at) > 130.0)
        return c;
    float2 d = p - at;
    if (d.x > 8.0 && d.x < 110.0)
    {
        float wave = sin(d.x * 0.09 - time * 2.0) * 12.0 * saturate((d.x - 8.0) / 40.0);
        c = over(c, float3(0.75, 0.75, 0.80), fill(abs(d.y - wave) - 1.0));
    }
    float3 suit = float3(0.93, 0.93, 0.95);
    c = over(c, float3(0.62, 0.64, 0.70), fill(box(q - float2(-10.0, 1.0), float2(5.0, 11.0), 2.0)));
    float limbs = min(capsule(q, float2(-7.0, -2.0), float2(-18.0, -10.0), 3.6), capsule(q, float2(7.0, -2.0), float2(19.0, 5.0), 3.6));
    limbs = min(limbs, min(capsule(q, float2(-4.0, 12.0), float2(-10.0, 27.0), 4.2), capsule(q, float2(4.0, 12.0), float2(12.0, 25.0), 4.2)));
    c = over(c, suit, fill(limbs));
    c = over(c, suit, fill(box(q - float2(0.0, 4.0), float2(9.0, 11.0), 6.0)));
    c = over(c, float3(0.90, 0.35, 0.25), fill(box(q - float2(0.0, 3.0), float2(4.0, 3.0), 1.0)));
    c = over(c, suit, fill(disc(q - float2(0.0, -15.0), 11.0)));
    c = over(c, float3(0.10, 0.20, 0.42), fill(box(q - float2(1.0, -15.0), float2(8.0, 6.0), 5.5)));
    return over(c, float3(0.75, 0.90, 1.0), fill(disc(q - float2(4.5, -18.0), 1.8)));
}

float4 meteorAct(float2 p, float2 res, float t)
{
    float3 col = float3(0, 0, 0);
    float2 dir = normalize(float2(-0.75, 0.66));
    [loop] for (int i = 0; i < 10; i++)
    {
        float2 r = hash2(float2(i, 7.3));
        float life = (t - r.x * 14.0) / 1.7;
        if (life <= 0.0 || life >= 1.0)
            continue;
        float2 head = float2(res.x * (0.15 + 1.05 * r.y), -15.0) + dir * life * res.y * 1.1;
        float2 d = p - head;
        float back = -dot(d, dir);
        float away = abs(d.x * dir.y - d.y * dir.x);
        float k = saturate(back / 130.0);
        float tail = step(0.0, back) * (1.0 - k) * (1.0 - k) * (1.0 - smoothstep(0.0, 1.0 + 2.5 * (1.0 - k), away));
        col += (float3(1.0, 0.80, 0.45) * tail + exp(-dot(d, d) / 8.0)) * (1.0 - smoothstep(0.7, 1.0, life));
    }
    return light(col);
}

// Side-view warships drawn facing right. Hull spans about x -45..55.
float4 exhaust(float4 c, float2 q, float nozzle, float y, float len)
{
    float back = nozzle - q.x;
    if (back < 0.0 || back > len)
        return c;
    float k = 1.0 - back / len;
    float flicker = 0.85 + 0.15 * sin(time * 25.0 + back * 0.6 + y);
    float glow = (1.0 - smoothstep(0.3, 1.2 + 1.8 * k, abs(q.y - y))) * k * k * flicker;
    return over(c, lerp(float3(0.10, 0.60, 0.95), float3(0.85, 1.0, 1.0), k * k), glow);
}

// Metal shading: lit from above, with faint panel seams.
float3 metal(float2 q, float base)
{
    float seam = step(0.86, frac(q.x * 0.13 + step(0.0, q.y) * 0.5));
    float shade = base * (1.0 - 0.035 * q.y) * (1.0 - 0.18 * seam);
    return float3(0.92, 0.97, 1.08) * clamp(shade, 0.12, 0.95);
}

// A row of tiny windows between x0 and x1.
float4 windows(float4 c, float2 q, float x0, float x1, float y, float3 tone)
{
    if (q.x < x0 || q.x > x1 || abs(q.y - y) > 1.6)
        return c;
    float cell = floor(q.x / 3.2);
    float lit = step(0.25, hash2(float2(cell, y)).x);
    float dot_ = 1.0 - smoothstep(0.5, 1.1, length(float2(frac(q.x / 3.2) * 3.2 - 1.6, q.y - y)));
    return over(c, tone, dot_ * lit);
}

float4 cruiser(float4 c, float2 q)
{
    c = exhaust(c, q, -44.0, -5.0, 34.0);
    c = exhaust(c, q, -44.0, 0.0, 46.0);
    c = exhaust(c, q, -44.0, 5.0, 34.0);
    float fin = min(capsule(q, float2(-10.0, 4.0), float2(-24.0, 14.0), 1.8), box(q - float2(-22.0, 13.0), float2(7.0, 1.2), 0.5));
    c = over(c, metal(q, 0.34), fill(fin));
    float mast = min(capsule(q, float2(-18.0, -16.0), float2(-18.0, -26.0), 0.6), capsule(q, float2(-12.0, -14.0), float2(-7.0, -21.0), 0.5));
    c = over(c, metal(q, 0.55), fill(mast));
    float tower = min(box(q - float2(-17.0, -13.0), float2(5.0, 5.0), 1.0), box(q - float2(-16.0, -18.0), float2(7.0, 1.8), 0.7));
    c = over(c, metal(q, 0.30), fill(tower));
    float deck = min(box(q - float2(-9.0, -8.0), float2(18.0, 3.0), 1.0), box(q - float2(13.0, -7.0), float2(6.0, 2.0), 0.6));
    c = over(c, metal(q, 0.36), fill(deck));
    float upper = -6.5 * saturate((56.0 - q.x) / 46.0);
    float lower = 6.0 * saturate((58.0 - q.x) / 62.0) + 0.5;
    float hull = max(max(q.y - lower, upper - q.y), max(-32.0 - q.x, q.x - 56.0));
    c = over(c, metal(q, 0.48), fill(hull));
    c = over(c, float3(0.10, 0.11, 0.15), fill(max(hull, abs(q.y - 1.0) - 0.6)));
    c = over(c, metal(q, 0.40), fill(box(q - float2(-37.0, 0.0), float2(7.0, 8.5), 1.5)));
    float stripes = min(box(q - float2(-38.0, 0.0), float2(1.2, 8.0), 0.3), box(q - float2(-34.0, 0.0), float2(0.8, 8.0), 0.3));
    c = over(c, float3(0.78, 0.16, 0.14), fill(stripes));
    c = windows(c, q, -28.0, 34.0, -2.0, float3(1.0, 0.85, 0.45));
    c = windows(c, q, -28.0, 18.0, 3.2, float3(1.0, 0.85, 0.45));
    c = windows(c, q, -24.0, 6.0, -8.0, float3(0.55, 0.90, 1.0));
    float beacon = fill(disc(q - float2(-18.0, -27.0), 1.3)) * step(0.5, frac(time * 0.9));
    return over(c, float3(1.0, 0.25, 0.20), beacon);
}

float4 carrier(float4 c, float2 q)
{
    c = exhaust(c, q, -58.0, -6.0, 38.0);
    c = exhaust(c, q, -58.0, 4.0, 38.0);
    float tower = min(box(q - float2(-28.0, -12.0), float2(6.0, 7.0), 1.0), box(q - float2(-26.0, -19.0), float2(9.0, 2.0), 0.8));
    c = over(c, metal(q, 0.32), fill(tower));
    c = over(c, metal(q, 0.55), fill(capsule(q, float2(-31.0, -20.0), float2(-31.0, -28.0), 0.6)));
    // Spine, then the pointed prow.
    c = over(c, metal(q, 0.46), fill(box(q - float2(-2.0, -3.0), float2(46.0, 3.5), 1.0)));
    float upper = -8.0 * saturate((68.0 - q.x) / 24.0);
    float lower = 6.0 * saturate((68.0 - q.x) / 30.0);
    float prow = max(max(q.y - lower, upper - q.y), max(40.0 - q.x, q.x - 68.0));
    c = over(c, metal(q, 0.50), fill(prow));
    // Cargo pods slung under the spine.
    [loop] for (int i = 0; i < 8; i++)
    {
        float2 pod = q - float2(-33.0 + i * 9.4, 6.0);
        c = over(c, metal(pod, 0.30), fill(box(pod, float2(4.2, 5.5), 1.0)));
        c = over(c, float3(0.30, 0.60, 1.0), fill(box(pod - float2(0.0, 2.5), float2(2.6, 1.0), 0.4)));
    }
    c = over(c, metal(q, 0.38), fill(box(q - float2(-48.0, -1.0), float2(10.0, 11.0), 1.5)));
    float stripes = min(box(q - float2(-50.0, -1.0), float2(1.5, 10.5), 0.3), box(q - float2(-44.0, -1.0), float2(1.5, 10.5), 0.3));
    c = over(c, float3(0.80, 0.18, 0.14), fill(stripes));
    c = windows(c, q, -38.0, 52.0, -3.5, float3(1.0, 0.85, 0.45));
    return windows(c, q, -34.0, -20.0, -13.0, float3(0.55, 0.90, 1.0));
}

// Heavy gunship with long turrets.
float4 battleship(float4 c, float2 q)
{
    c = exhaust(c, q, -50.0, -5.0, 40.0);
    c = exhaust(c, q, -50.0, 5.0, 40.0);
    [loop] for (int i = 0; i < 3; i++)
    {
        float x = -22.0 + i * 24.0;
        float2 gun = q - float2(x, -10.0 + i);
        c = over(c, metal(gun, 0.55), fill(min(capsule(gun, float2(2.0, -2.0), float2(17.0, -2.0), 0.9),
                                                capsule(gun, float2(2.0, 0.5), float2(17.0, 0.5), 0.9))));
        c = over(c, metal(gun, 0.34), fill(box(gun, float2(6.0, 3.5), 2.0)));
    }
    float tower = min(box(q - float2(-32.0, -13.0), float2(6.0, 7.0), 1.0), capsule(q, float2(-34.0, -18.0), float2(-34.0, -27.0), 0.6));
    c = over(c, metal(q, 0.32), fill(tower));
    float upper = -7.0 * saturate((62.0 - q.x) / 20.0);
    float lower = 9.0 * saturate((62.0 - q.x) / 36.0);
    float hull = max(max(q.y - lower, upper - q.y), max(-50.0 - q.x, q.x - 62.0));
    c = over(c, metal(q, 0.44), fill(hull));
    c = over(c, float3(0.70, 0.14, 0.12), fill(max(hull, abs(q.y - 3.0) - 1.1)));
    c = windows(c, q, -42.0, 40.0, -2.5, float3(1.0, 0.85, 0.45));
    return windows(c, q, -42.0, 24.0, 6.0, float3(1.0, 0.85, 0.45));
}

// Explorer with a spinning habitat ring.
float4 ringship(float4 c, float2 q)
{
    c = exhaust(c, q, -46.0, 0.0, 44.0);
    float2 e = (q - float2(4.0, 0.0)) / float2(0.34, 1.0);
    float ring = abs(length(e) - 23.0) - 2.6;
    float behind = step(q.x, 4.0);
    float lamp = step(0.6, frac(atan2(e.y, e.x) * 2.6 + time * 0.8));
    float3 ringTone = lerp(metal(q, 0.50), float3(0.55, 0.90, 1.0), lamp);
    c = over(c, ringTone * 0.6, fill(ring) * behind);
    c = over(c, metal(q, 0.50), fill(box(q, float2(44.0, 3.0), 1.5)));
    c = over(c, metal(q, 0.45), fill(capsule(e * float2(0.34, 1.0), float2(0.0, -23.0), float2(0.0, 23.0), 0.9)));
    c = over(c, metal(q, 0.55), fill(disc(q - float2(44.0, 0.0), 8.0)));
    c = over(c, float3(0.15, 0.30, 0.55), fill(box(q - float2(47.0, -1.0), float2(4.0, 2.0), 1.8)));
    c = over(c, metal(q, 0.38), fill(box(q - float2(-38.0, 0.0), float2(9.0, 7.0), 2.0)));
    c = windows(c, q, -28.0, 34.0, 0.0, float3(1.0, 0.85, 0.45));
    return over(c, ringTone, fill(ring) * (1.0 - behind));
}

// Dark stealth wedge with glowing edges.
float4 wedge(float4 c, float2 q)
{
    c = exhaust(c, q, -40.0, -3.0, 30.0);
    c = exhaust(c, q, -40.0, 4.0, 30.0);
    float slope = (58.0 - q.x) / 98.0;
    float hull = max(max(q.y - 8.0 * saturate(slope), -16.0 * saturate(slope) - q.y), max(-40.0 - q.x, q.x - 58.0));
    c = over(c, metal(q, 0.20), fill(hull));
    float edge = fill(abs(hull + 0.8) - 0.7);
    float pulse = 0.6 + 0.4 * sin(time * 2.0 - q.x * 0.08);
    c = over(c, float3(0.85, 0.20, 0.95), edge * pulse);
    c = over(c, metal(q, 0.30), fill(box(q - float2(-22.0, -13.0), float2(7.0, 4.0), 2.5)));
    return windows(c, q, -34.0, 20.0, 1.0, float3(1.0, 0.35, 0.35));
}

float4 warship(float4 c, float2 q, int kind)
{
    [branch] if (kind == 0) c = cruiser(c, q);
    else [branch] if (kind == 1) c = carrier(c, q);
    else [branch] if (kind == 2) c = battleship(c, q);
    else [branch] if (kind == 3) c = ringship(c, q);
    else [branch] if (kind == 4) c = wedge(c, q);
    else
    {
        // Convoy: a leader and two escorts.
        c = cruiser(c, (q - float2(-62.0, -24.0)) * 2.2);
        c = cruiser(c, (q - float2(-70.0, 22.0)) * 2.2);
        c = cruiser(c, q);
    }
    return c;
}

float4 shipShape(float4 c, float2 q)
{
    return ringship(c, q * 2.0);
}

// Jump gate in the Cowboy Bebop spirit: a big tilted steel ring with pods,
// violet-white energy inside and amber lamps marking the approach.
static const float GATE_TILT = 0.40;  // width of the ring compared to its height

// The steel ring. half = 0 draws all of it, +1 or -1 only that side (to cover a ship).
float4 gateRing(float4 c, float2 d, float size, float half_)
{
    if (size < 1.0 || abs(d.x) > size * 1.6 || abs(d.y) > size * 1.6)
        return c;
    if (half_ != 0.0 && d.x * half_ < 0.0)
        return c;
    float2 e = d / float2(GATE_TILT, 1.0);
    float r = length(e) / size;
    float ang = atan2(e.y, e.x);
    // Distance to the rim in pixels, so it keeps an even thickness.
    float2 grad = e / float2(GATE_TILT, 1.0) / max(length(e), 0.01);
    float away = (length(e) - size) / max(length(grad), 0.01);

    float2 back = d - float2(size * 0.10, 0.0);  // second rim behind gives depth
    float2 eb = back / float2(GATE_TILT, 1.0);
    float2 gb = eb / float2(GATE_TILT, 1.0) / max(length(eb), 0.01);
    float awayB = (length(eb) - size) / max(length(gb), 0.01);
    c = over(c, float3(0.30, 0.24, 0.10), fill(abs(awayB) - size * 0.050));

    float panel = step(0.86, frac(ang * 3.8197));  // 24 segments
    float lit = 0.75 - 0.25 * sin(ang);
    c = over(c, float3(0.92, 0.74, 0.22) * lit * (1.0 - 0.45 * panel), fill(abs(away) - size * 0.085));
    float blink = step(0.5, frac(ang * 1.9099 - time * 0.9));  // chasing lamps
    float bulb = fill(abs(away) - size * 0.025) * step(0.60, frac(ang * 1.9099 * 2.0));
    c = over(c, lerp(float3(0.45, 0.30, 0.10), float3(1.0, 0.97, 0.80), blink), bulb);

    // Pods bolted to the top and bottom of the ring.
    float2 q = float2(d.x - size * 0.05, abs(d.y) - size * 1.02);
    c = over(c, float3(0.55, 0.57, 0.64), fill(box(q, float2(size * 0.20, size * 0.12), 2.0)));
    c = over(c, float3(0.55, 0.57, 0.64), fill(capsule(q, float2(0.0, size * 0.10), float2(0.0, size * 0.36), 0.8)));
    float beacon = fill(disc(q - float2(0.0, size * 0.39), 1.8)) * step(0.5, frac(time * 1.2));
    c = over(c, float3(1.0, 0.25, 0.20), beacon);
    return over(c, float3(0.60, 0.90, 1.0), fill(box(q, float2(size * 0.11, size * 0.025), 0.5)));
}

float4 portal(float4 c, float2 d, float size)
{
    if (size < 1.0 || abs(d.x) > size * 3.6 || abs(d.y) > size * 1.8)
        return c;

    // Two lanes of amber lamps closing in on the gate, running towards it.
    float open = saturate(size / 17.0);
    float spacing = size * 0.30;
    float run = abs(d.x) + time * 12.0;
    float centre = abs(d.x) - (frac(run / spacing) - 0.5) * spacing;  // this lamp's x
    if (centre > size * 0.90 && centre < size * 3.4)
    {
        float lampY = size * (0.95 + centre / size * 0.17);
        float lamp = length(float2(abs(d.x) - centre, abs(d.y) - lampY));
        float fade = (1.0 - smoothstep(size * 2.0, size * 3.4, centre)) * smoothstep(size * 0.95, size * 1.30, centre);
        c = over(c, float3(1.0, 0.58, 0.12), (1.0 - smoothstep(0.9, 1.9, lamp)) * fade * open);
    }

    float2 e = d / float2(GATE_TILT, 1.0);
    float r = length(e) / size;
    float ang = atan2(e.y, e.x);

    // Swirling membrane: soft spiral arms fading into a bright centre.
    float swirl_ = 0.5 + 0.5 * sin(r * 13.0 - time * 5.0 + ang * 2.0);
    float3 heart = lerp(float3(0.30, 0.24, 0.75), float3(0.70, 0.75, 1.0), swirl_ * smoothstep(0.1, 0.6, r));
    heart = lerp(float3(1.0, 1.0, 1.0), heart, smoothstep(0.0, 0.75, r));
    c = over(c, heart, (1.0 - smoothstep(0.86, 0.96, r)) * 0.94);

    // Energy licking off the rim.
    float wisp = 0.5 + 0.5 * sin(ang * 3.0 - time * 5.0 + r * 7.0);
    float outer = exp(-pow((r - 1.16 - 0.05 * sin(ang * 5.0 + time * 4.0)) * 6.0, 2.0)) * (0.35 + 0.65 * wisp * wisp);
    c = over(c, float3(0.68, 0.62, 1.0), outer);

    return gateRing(c, d, size, 0.0);
}

// The streak of light a ship makes as it punches through a gate.
float4 jumpFlash(float4 c, float2 d, float side, float power)
{
    if (power <= 0.0 || abs(d.x) > 130.0 || abs(d.y) > 14.0)
        return c;
    float along = d.x * side;
    float len = along < 0.0 ? 110.0 : 16.0;
    float k = saturate(1.0 - abs(along) / len);
    float beam = k * k * (1.0 - smoothstep(0.5, 1.5 + 7.0 * k * k, abs(d.y)));
    return over(c, lerp(float3(1.0, 0.82, 0.35), float3(1.0, 1.0, 0.92), k * k), beam * power);
}

float4 wormholeAct(float2 p, float2 res, float t)
{
    float2 inA = res * float2(0.68, 0.46);
    float2 outB = res * float2(0.22, 0.30);
    float4 c = float4(0, 0, 0, 0);
    c = portal(c, p - inA, 34.0 * smoothstep(0.5, 2.5, t) * (1.0 - smoothstep(8.5, 9.8, t)));
    c = portal(c, p - outB, 34.0 * smoothstep(9.8, 11.0, t) * (1.0 - smoothstep(15.0, 16.5, t)));
    if (t > 2.0 && t < 8.6)
    {
        float k = smoothstep(2.0, 8.6, t);
        float2 at = lerp(float2(-30.0, res.y * 0.62), inA, k);
        float shrink = 1.35 * (1.0 - smoothstep(0.72, 1.0, k)) + 0.05;
        c = shipShape(c, turned(p - at, atan2(inA.y - res.y * 0.62, inA.x + 30.0)) / shrink);
    }
    if (t > 11.3 && t < 16.0)
    {
        float k = (t - 11.3) / 4.7;
        float2 end = float2(res.x * 0.55, -40.0);
        float2 at = lerp(outB, end, k * k);
        float grow = 0.1 + 1.25 * smoothstep(0.0, 0.3, k);
        c = shipShape(c, turned(p - at, atan2(end.y - outB.y, end.x - outB.x)) / grow);
    }
    return c;
}

float3 galaxy(float2 d, float spin, float3 tone)
{
    float2 q = turned(d, spin * 0.4) / float2(1.0, 0.55);
    float r = length(q);
    float ang = atan2(q.y, q.x);
    float arms = pow(0.5 + 0.5 * cos(2.0 * ang - spin * log(r + 4.0) * 7.0 + spin * time * 1.3), 3.0);
    float dust = 0.7 + 0.3 * sin(r * 0.9 + ang * 9.0);
    return tone * (arms * dust * exp(-r / 42.0) * smoothstep(3.0, 14.0, r)) * 1.3
         + float3(1.0, 0.92, 0.75) * exp(-r * r / 70.0);
}

float4 galaxyAct(float2 p, float2 res, float t)
{
    float2 mid = res * float2(0.45, 0.42);
    if (length(p - mid) > 420.0)
        return float4(0, 0, 0, 0);
    float k = smoothstep(1.0, 14.0, t);
    float dist = lerp(190.0, 8.0, k);
    float ang = 0.2 + 4.5 * k * k;
    float2 off = float2(cos(ang), sin(ang) * 0.5) * dist;
    float3 col = galaxy(p - mid - off, 1.0, float3(0.55, 0.70, 1.0))
               + galaxy(p - mid + off, -1.0, float3(1.0, 0.60, 0.75));
    // Bridge of stars pulled between them, then a burst at the merger.
    float bridge = exp(-pow(capsule(p - mid, -off, off, 0.0) / 9.0, 2.0)) * smoothstep(0.25, 0.7, k) * (1.0 - k) * 1.6;
    col += float3(0.85, 0.80, 1.0) * bridge;
    col += float3(1.0, 0.95, 0.90) * exp(-pow((t - 14.0) * 1.3, 2.0)) * exp(-dot(p - mid, p - mid) / 5000.0);
    return light(col * smoothstep(0.0, 1.5, t) * (1.0 - smoothstep(15.5, ACT_LENGTH, t)));
}

float4 auroraAct(float2 p, float2 res, float t)
{
    float3 col = float3(0, 0, 0);
    [loop] for (int i = 0; i < 3; i++)
    {
        float y0 = res.y * (0.16 + 0.09 * i) + sin(p.x * 0.008 + time * 0.6 + i * 2.1) * 32.0
                 + sin(p.x * 0.021 - time * 0.9 + i) * 13.0;
        float d = p.y - y0;
        float curtain = d < 0.0 ? exp(d / 75.0) : exp(-d / 7.0);
        float rays = 0.55 + 0.45 * sin(p.x * 0.09 + sin(p.x * 0.017 + time * 0.8 + i) * 5.0);
        float3 tone = lerp(float3(0.15, 1.0, 0.55), float3(0.60, 0.30, 1.0), saturate(-d / 90.0 + i * 0.18));
        col += tone * curtain * rays * 0.34;
    }
    float env = smoothstep(0.0, 3.0, t) * (1.0 - smoothstep(14.0, ACT_LENGTH, t));
    return light(col * env);
}

// ===== The great battle: blue fleet (left) against red fleet (right), 30 s =====
float2 battlePos(int i, float2 res, float t)
{
    float2 spot = float2(0.16, 0.24);
    if (i == 1) spot = float2(0.22, 0.52);
    if (i == 2) spot = float2(0.14, 0.78);
    if (i == 3) spot = float2(0.82, 0.30);
    if (i == 4) spot = float2(0.76, 0.58);
    if (i == 5) spot = float2(0.86, 0.80);
    float side = i < 3 ? -1.0 : 1.0;
    float2 at = spot * res;
    at.x += side * res.x * 0.45 * (1.0 - smoothstep(0.0, 4.0, t));  // arrive
    at.x += side * res.x * 0.50 * smoothstep(26.0, 30.0, t);        // leave
    at += float2(sin(t * 0.5 + i * 2.0) * 12.0, sin(t * 0.8 + i * 1.3) * 7.0);
    return at;
}

// When each ship is destroyed; 99 = it survives.
float deathTime(int i) { return i == 5 ? 14.0 : (i == 1 ? 19.0 : (i == 3 ? 23.5 : 99.0)); }

float4 blast(float4 c, float2 d, float age, float size)
{
    if (age < 0.0 || age > 1.0 || length(d) > size * 1.8)
        return c;
    float len = length(d);
    float ang = atan2(d.y, d.x);
    float ragged = 1.0 + 0.22 * sin(ang * 7.0 + size) + 0.13 * sin(ang * 13.0);
    float r = size * (0.25 + 0.75 * sqrt(age)) * ragged;
    float ball = (1.0 - smoothstep(r * 0.6, r, len)) * (1.0 - age);
    float3 tone = lerp(float3(1.0, 0.97, 0.80), float3(1.0, 0.35, 0.08), saturate(age * 1.6 + len / r * 0.5));
    c = over(c, tone, ball * 1.4);
    float wave = exp(-pow((len - size * 1.7 * age) / 2.5, 2.0)) * (1.0 - age) * 0.6;
    return over(c, float3(1.0, 0.80, 0.55), wave);
}

float4 battle(float2 p, float2 res)
{
    float4 c = float4(0, 0, 0, 0);
    if (scene != 20)
        return c;
    float t = sceneTime;
    float unit = clamp(res.x / 1400.0, 0.55, 1.0);

    // Ships.
    [loop] for (int i = 0; i < 6; i++)
    {
        float2 at = battlePos(i, res, t);
        float dead = t - deathTime(i);
        float2 q = (p - at) / (0.80 * unit);
        if (i >= 3)
            q.x = -q.x;
        if (abs(q.x) > 110.0 || abs(q.y) > 70.0 || dead > 2.5)
            continue;
        if (dead > 0.0)
        {
            // Broken in two, halves drifting apart.
            float half_ = q.x > 0.0 ? 1.0 : -1.0;
            q.x -= half_ * dead * 14.0;
            if (q.x * half_ < 0.0)
                continue;
            q = turned(q, half_ * dead * 0.18);
        }
        int kind = i == 0 ? 2 : (i == 1 ? 0 : (i == 2 ? 1 : (i == 3 ? 4 : (i == 4 ? 2 : 0))));
        float4 hull = warship(float4(0, 0, 0, 0), q, kind);
        float3 tone = hull.rgb / max(hull.a, 0.001);
        tone *= i < 3 ? float3(0.85, 0.98, 1.20) : float3(1.20, 0.82, 0.78);
        if (dead > 0.0)
            tone = lerp(tone, float3(0.25, 0.10, 0.05), saturate(dead));
        c = over(c, tone, hull.a * (1.0 - saturate(dead - 1.2)));
    }

    // Laser fire.
    [loop] for (int j = 0; j < 22; j++)
    {
        float every = 1.0 + 0.04 * ((uint)j % 7u);
        float clock = t - 3.5 - j * 0.137;
        if (clock < 0.0)
            continue;
        float shot = floor(clock / every);
        float born = 3.5 + j * 0.137 + shot * every;
        float2 r = hash2(float2(j * 3.7, shot + 1.0));
        int from = (int)((uint)j % 6u);
        int to = (from < 3 ? 3 : 0) + (int)(r.x * 2.999);
        if (born > 25.5 || born > deathTime(from) || born > deathTime(to))
            continue;
        float age = (clock - shot * every) / 0.55;
        float2 a = battlePos(from, res, born);
        float2 miss = (hash2(float2(shot, j + 9.0)) - 0.5) * float2(70.0, 26.0) * unit;
        float2 b = battlePos(to, res, born + 0.55) + miss;
        float3 tone = from < 3 ? float3(0.30, 0.85, 1.0) : float3(1.0, 0.28, 0.22);
        if (age < 1.0)
        {
            float2 dir = normalize(b - a);
            float2 head = lerp(a, b, age);
            float2 tail = head - dir * 34.0 * unit;
            float2 d = p - head;
            if (abs(d.x) < 50.0 && abs(d.y) < 50.0)
            {
                float sd = capsule(p, tail, head, 0.9);
                c = over(c, tone, exp(-max(sd, 0.0) * 0.6) * 0.55);
                c = over(c, float3(1.0, 1.0, 1.0), fill(sd));
            }
            c = over(c, tone, exp(-dot(p - a, p - a) / 30.0) * (1.0 - saturate(age * 4.0)));
        }
        else
            c = blast(c, p - b, (age - 1.0) / 0.9, (9.0 + 8.0 * r.y) * unit);
    }

    // Missiles curving in with smoke trails.
    [loop] for (int m = 0; m < 6; m++)
    {
        float born = 6.0 + m * 2.9;
        float age = (t - born) / 2.2;
        if (age < 0.0 || age > 1.5)
            continue;
        int from = (int)((uint)m % 2u == 0u ? (uint)m % 3u : 4u);
        int to = from < 3 ? 4 : 0;
        float2 a = battlePos(from, res, born);
        float2 b = battlePos(to, res, born + 2.2);
        float2 ctrl = (a + b) * 0.5 + float2(0.0, ((int)((uint)m % 3u) - 1) * 0.28 * res.y - 40.0);
        if (age < 1.0)
        {
            [loop] for (int k = 0; k < 12; k++)
            {
                float u = age - k * 0.022;
                if (u < 0.0)
                    continue;
                float2 at = lerp(lerp(a, ctrl, u), lerp(ctrl, b, u), u);
                float2 d = p - at;
                float size = 1.6 + k * 0.35;
                if (dot(d, d) < 80.0)
                    c = over(c, k == 0 ? float3(1.0, 0.95, 0.6) : float3(0.55, 0.55, 0.60),
                             (1.0 - smoothstep(size * 0.4, size, length(d))) * (1.0 - k / 13.0));
            }
        }
        else
            c = blast(c, p - b, (age - 1.0) * 2.0, 26.0 * unit);
    }

    // Ships going up in flames.
    [loop] for (int n = 0; n < 6; n++)
    {
        float dead = t - deathTime(n);
        if (dead < -0.6 || dead > 2.6)
            continue;
        float2 at = battlePos(n, res, t);
        [loop] for (int e = 0; e < 4; e++)
        {
            float2 off = (hash2(float2(n + 2.0, e + 5.0)) - 0.5) * float2(80.0, 30.0) * unit;
            c = blast(c, p - at - off, (dead + 0.6 - e * 0.2) / 0.8, 22.0 * unit);
        }
        c = blast(c, p - at, dead / 1.8, 85.0 * unit);
    }
    return c;
}

float4 show(float2 p, float2 res)
{
    float t = sceneTime;
    int act = scene;
    float4 c = float4(0, 0, 0, 0);
    if (act < 0 || act > 6)
        return c;
    [branch] if (act == 0) c = saturnAct(p, res, t);
    else [branch] if (act == 1) c = novaAct(p, res, t);
    else [branch] if (act == 2) c = astronautAct(p, res, t);
    else [branch] if (act == 3) c = meteorAct(p, res, t);
    else [branch] if (act == 4) c = wormholeAct(p, res, t);
    else [branch] if (act == 5) c = galaxyAct(p, res, t);
    else c = auroraAct(p, res, t);
    return c;
}

// ===== Far-off fleet: ships leave one jump gate, cruise slowly, enter another =====
float4 fleet(float2 p, float2 res)
{
    float4 c = float4(0, 0, 0, 0);
    if (scene == 20)
        return c;
    [loop] for (int i = 0; i < 3; i++)
    {
        float cycle = 60.0;
        float clock = time + i * 20.0;
        float t = fmod(clock, cycle);
        if (t > 34.0)
            continue;
        float2 r = hash2(float2(floor(clock / cycle), i * 13.1 + 2.0));
        // Six designs; each lane moves to the next one on every trip.
        int kind = (int)fmod(floor(clock / cycle) + i * 2.0 + (i == 0 ? 5.0 : 0.0), 6.0);
        float side = i == 1 ? -1.0 : 1.0;
        float y = res.y * (i == 0 ? 0.13 : (i == 1 ? 0.47 : 0.87));
        float2 from = float2(res.x * (side > 0.0 ? 0.08 + 0.20 * r.x : 0.92 - 0.20 * r.x), y);
        float2 to = from + float2(side * res.x * (0.48 + 0.14 * r.y), (r.y - 0.5) * res.y * 0.12);
        float4 one = float4(0, 0, 0, 0);
        float gateA = 40.0 * smoothstep(0.0, 1.5, t) * (1.0 - smoothstep(6.5, 8.0, t));
        float gateB = 40.0 * smoothstep(24.0, 25.5, t) * (1.0 - smoothstep(32.0, 33.5, t));
        one = portal(one, p - from, gateA);
        one = portal(one, p - to, gateB);
        // The ship starts hidden behind the first gate and ends behind the second.
        float k = saturate((t - 1.5) / 29.5);
        float2 at = lerp(from - float2(side * 45.0, 0.0), to + float2(side * 75.0, 0.0), k);
        at.y = lerp(from.y, to.y, saturate((at.x - from.x) / (to.x - from.x)));
        if (t > 1.5 && t < 31.0 && length(p - at) < 130.0)
        {
            float2 q = (p - at) / 0.62;
            q.x *= side;  // mirror rather than rotate, so nobody flies upside down
            float shown = smoothstep(-1.0, 1.0, (p.x - from.x) * side)
                        * smoothstep(-1.0, 1.0, (to.x - p.x) * side);
            float4 flown = warship(one, q, kind);
            one = lerp(one, flown, shown);
            // Near side of each ring passes in front of the hull.
            one = gateRing(one, p - from, gateA, side);
            one = gateRing(one, p - to, gateB, -side);
        }
        one = jumpFlash(one, p - from, side, smoothstep(1.2, 1.7, t) * (1.0 - smoothstep(2.2, 3.4, t)));
        one = jumpFlash(one, p - to, side, smoothstep(29.3, 30.3, t) * (1.0 - smoothstep(30.6, 31.8, t)));
        // Dimmer than the foreground, so they read as far away.
        c = over(c, one.rgb / max(one.a, 0.001), one.a * 0.90);
    }
    return c;
}

// Faint drifting nebula: layered value noise, so it looks like dust, not blobs.
float noise(float2 p)
{
    float2 i = floor(p), f = p - i;
    float2 u = f * f * (3.0 - 2.0 * f);
    return lerp(lerp(hash2(i).x, hash2(i + float2(1, 0)).x, u.x),
                lerp(hash2(i + float2(0, 1)).x, hash2(i + float2(1, 1)).x, u.x), u.y);
}

float4 nebula(float2 p, float2 res)
{
    float2 q = p / res.y * 3.2 + float2(time * 0.010, 0.0);
    float2 r = q + noise(q * 1.3 + 3.0) * 0.9;
    float n = 0.0, amp = 0.5;
    [loop] for (int i = 0; i < 4; i++)
    {
        n += noise(r) * amp;
        r = float2(1.6 * r.x + 1.2 * r.y, -1.2 * r.x + 1.6 * r.y) + float2(5.3, 1.7);
        amp *= 0.5;
    }
    float a = smoothstep(0.34, 0.80, n / 0.9375);
    float3 col = lerp(float3(0.10, 0.13, 0.34), float3(0.20, 0.11, 0.32), noise(q * 0.6 + 31.0)) * a * 0.85;
    return float4(col, saturate(max(col.r, max(col.g, col.b))));
}

float4 main(float4 pos : SV_POSITION, float2 tex : TEXCOORD) : SV_TARGET
{
    pickScene();
    float4 color = shaderTexture.Sample(samplerState, tex);
    float2 p = pos.xy / scale;
    float2 res = resolution / scale;

    float3 sky = stars(p, 34.0, 1.4, 0.35, 1.0, 0.0) * 0.90
               + stars(p, 70.0, 1.9, 0.30, 2.0, 12.0) * 1.20
               + stars(p, 170.0, 3.0, 0.45, 3.0, 32.0) * 1.35;
    float cover = saturate(max(sky.r, max(sky.g, sky.b)));
    float4 mist = nebula(p, res);
    sky += mist.rgb;
    cover = saturate(cover + mist.a * (1.0 - cover));

    float4 ships = fleet(p, res);
    sky = sky * (1.0 - ships.a) + ships.rgb;
    cover = saturate(cover * (1.0 - ships.a) + ships.a);

    float4 hole = blackHole(p, res);
    sky = sky * (1.0 - hole.a) + hole.rgb;
    cover = saturate(cover * (1.0 - hole.a) + hole.a);

    float4 eaten = meal(p, res);
    sky = sky * (1.0 - eaten.a) + eaten.rgb;
    cover = saturate(cover * (1.0 - eaten.a) + eaten.a);

    float3 pulsar = neutron(p, res);
    sky += pulsar;
    cover = saturate(cover + max(pulsar.g, pulsar.b));

    float4 body = planet(p, res);
    sky = sky * (1.0 - saturate(body.a)) + body.rgb;
    cover = saturate(cover * (1.0 - body.a) + body.a);

    float3 streak = comet(p, res);
    sky += streak;
    cover = saturate(cover + max(streak.r, max(streak.g, streak.b)));

    float4 war = battle(p, res);
    sky = sky * (1.0 - war.a) + war.rgb;
    cover = saturate(cover * (1.0 - war.a) + war.a);

    float4 act = show(p, res);
    sky = sky * (1.0 - act.a) + act.rgb;
    cover = saturate(cover * (1.0 - act.a) + act.a);

    // Keep bright text readable.
    float ink = saturate((max(color.r, max(color.g, color.b)) - 0.2) * 2.5);
    float keep = 1.0 - 0.85 * ink;

    // Premultiplied alpha: keeps the acrylic background see-through.
    return float4(color.rgb * (1.0 - cover * keep) + saturate(sky) * keep,
                  color.a * (1.0 - cover * keep) + cover * keep);
}
