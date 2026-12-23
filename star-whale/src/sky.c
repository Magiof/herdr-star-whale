#include "sky.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>
#define TAU 6.2831853f
static float rnd(int a, int b) { uint64_t x = (uint64_t)(a * 1000003LL + b * 7919LL + 77) * 0x9e3779b97f4a7c15ULL; x = (x ^ x >> 30) * 0xbf58476d1ce4e5b9ULL; x = (x ^ x >> 27) * 0x94d049bb133111ebULL; return (x ^ x >> 31 & 0xffffff ? (float)((x ^ x >> 31) & 0xffffff) : 0) / 16777216.f; }
static float clampf(float x, float a, float b) { return x < a ? a : x > b ? b : x; }
static uint32_t blend(uint32_t a, uint32_t b, float k) { uint32_t o = 0xff000000u; for (int i = 0; i < 24; i += 8) { float u = a >> i & 255, v = b >> i & 255; o |= (uint32_t)(u + (v - u) * k + .5f) << i; } return o; }
static void put(uint32_t *px, int W, int H, int x, int y, uint32_t c, float k) { if (x >= 0 && y >= 0 && x < W && y < H) px[y * W + x] = k >= 1 ? c : blend(px[y * W + x], c, k); }
void star_draw(uint32_t *px, int W, int H, int x, int y, int kind, float power, uint32_t color) {
  put(px, W, H, x, y, kind ? 0xffffffffu : color, .25f + .75f * power); for (int d = 1; d <= kind; d++) { float k = (d == 1 ? .85f : .45f) * power - (kind == 1 ? .1f : 0); if (k > .08f) { put(px, W, H, x + d, y, color, k); put(px, W, H, x - d, y, color, k); put(px, W, H, x, y + d, color, k); put(px, W, H, x, y - d, color, k); } }
}

// ── 구름: 큰 덩어리 옆과 위에 작은 덩어리를 붙인 윤곽에, 달빛 받는 쪽으로만 밝은 테를 두른다 ──
typedef struct { float x, y, r; int front; } Puff;
typedef struct { float base, tall, wide; int seed; uint32_t ink[5]; } Layer;       // 밑선, 솟는 높이, 덩어리 폭, 색(테두리, 밝음, 몸, 안쪽 그늘, 바닥 안개)
static int puffs(const Layer *l, float span, Puff *p, int most) {
  int n = 0, heaps = (int)fmaxf(2, roundf(span / l->wide)); float step = span / heaps;
  for (int i = 0; i < heaps && n + 14 < most; i++) { int q = l->seed * 97 + i; float size = .40f + .60f * rnd(q, 1), R = l->tall * .52f * size, cx = (i + .15f + .7f * rnd(q, 2)) * step, cy = l->base - l->tall * size + R; p[n++] = (Puff){cx, cy, R, 0};
    for (int s = -1; s <= 1; s += 2) { float x = cx, y = cy, r = R; int k = 2 + (int)(3 * rnd(q, 3 + s)); for (int j = 0; j < k; j++) { float next = r * (.66f + .22f * rnd(q * 7 + j, 8 + s)); x += s * (r * .62f + next * .55f); y = fminf(l->base - next * .22f, y + (r - next) * .9f + l->tall * .10f * (.4f + rnd(q * 5 + j, 12 + s))); r = fmaxf(2.2f, next); p[n++] = (Puff){x, y, r, 0}; } }
    for (int j = 0; j < 3; j++) { float r = R * (.30f + .22f * rnd(q * 3 + j, 20)), a = -1.2f + 1.5f * rnd(q * 3 + j, 21); p[n++] = (Puff){cx + R * .92f * sinf(a), cy - R * .82f * cosf(a), r, 0}; }                       // 머리의 잔 덩어리
    for (int j = 0; j < 2; j++) { float r = R * (.42f + .22f * rnd(q * 3 + j, 30)); p[n++] = (Puff){cx + (j ? .55f : -.62f) * R * (1 + .4f * rnd(q, 31 + j)), cy + R * (.55f + .3f * rnd(q, 33 + j)), r, 1}; } }                 // 앞에 겹친 덩어리
  return n;
}
static int covers(const Puff *p, int n, float base, float span, float x, float y, int front) { if (!front && y >= base) return 1; for (int i = 0; i < n; i++) if (p[i].front == front) { float dx = x - p[i].x, dy = y - p[i].y; dx -= span * roundf(dx / span); if (dx * dx + dy * dy < p[i].r * p[i].r) return 1; } return 0; }
/// 가로 span, 세로 h의 구름 띠를 색 번호로 그린다. 양 끝이 이어진다.
static void strip(const Layer *l, uint8_t *out, int span, int h) {
  static Puff p[900]; int n = puffs(l, span, p, 900); uint8_t *m[2]; for (int f = 0; f < 2; f++) { m[f] = malloc((long)span * h); for (int y = 0; y < h; y++) for (int x = 0; x < span; x++) m[f][y * span + x] = covers(p, n, l->base, span, x + .5f, y + .5f, f); }
  #define IN(f_, x_, y_) ((y_) < 0 ? 0 : (y_) >= h ? 1 : m[f_][(y_) * span + ((x_) % span + span) % span])
  int wide = l->tall > 26 ? 3 : 2; for (int x = 0; x < span; x++) for (int y = 0; y < h; y++) { int t = 0; if (IN(0, x, y)) { t = 3; if (y > l->base - l->tall * .16f) t = 5; else if (!IN(0, x + 1, y - 1) || !IN(0, x, y - 1)) t = 1; else if (!IN(0, x + wide, y - wide) || !IN(0, x + 1, y - wide - 1)) t = 2; else if (IN(1, x, y)) { if (!IN(1, x + 1, y - 1) || !IN(1, x, y - 1)) t = 2; } else if (IN(1, x - 2, y + 2) || IN(1, x - 1, y + 1)) t = 4; } out[y * span + x] = t; }
  free(m[0]); free(m[1]);
}
static void bank(uint32_t *px, int W, int H, const Layer *l) { int span = W + CLOUD_LOOP; uint8_t *d = malloc((long)span * H); strip(l, d, span, H); for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { int t = d[y * span + x]; if (t) px[y * W + x] = hex(l->ink[t - 1]); } free(d); }
int cloud_strip(uint8_t *dots, int W, int H, int full, uint32_t *ink) {
  Layer l = {H - full * .050f - 1, full * .125f, full * .52f, 41, {0xe2ccfa, 0xa391e2, 0x7768c6, 0x6658b6, 0x6054b0}}; strip(&l, dots, W + CLOUD_LOOP, H); ink[0] = 0; for (int i = 0; i < 5; i++) ink[i + 1] = hex(l.ink[i]); return 6;
}

// ── 별자리 ──
typedef struct { int n; float p[10][2]; int t; int tie[12][2]; } Figure;
static const Figure FIGURES[] = {
  {7, {{0, .10f}, {.20f, 0}, {.36f, .14f}, {.55f, .27f}, {.62f, .66f}, {.95f, .66f}, {1, .22f}}, 7, {{0, 1}, {1, 2}, {2, 3}, {3, 4}, {4, 5}, {5, 6}, {6, 3}}},                       // 북두칠성
  {5, {{0, .20f}, {.24f, .85f}, {.50f, .30f}, {.74f, 1}, {1, .35f}}, 4, {{0, 1}, {1, 2}, {2, 3}, {3, 4}}},                                                                     // 카시오페이아
  {8, {{.10f, 0}, {.85f, .08f}, {.36f, .50f}, {.50f, .46f}, {.64f, .42f}, {.18f, 1}, {.95f, .92f}, {.52f, -.22f}}, 9, {{0, 2}, {1, 4}, {2, 3}, {3, 4}, {2, 5}, {4, 6}, {5, 6}, {0, 7}, {7, 1}}},   // 오리온
  {6, {{0, .62f}, {.30f, .48f}, {.62f, .36f}, {1, .22f}, {.42f, 0}, {.78f, .86f}}, 5, {{0, 1}, {1, 2}, {2, 3}, {4, 2}, {2, 5}}}};                                               // 백조
static void tie(uint32_t *px, int W, int H, float x0, float y0, float x1, float y1, uint32_t c) { int n = (int)fmaxf(fabsf(x1 - x0), fabsf(y1 - y0)) + 1; for (int i = 3; i <= n - 3; i++) { float k = (float)i / n; put(px, W, H, (int)floorf(x0 + (x1 - x0) * k), (int)floorf(y0 + (y1 - y0) * k), c, 1); } }

int sky_draw(uint32_t *px, int W, int H, uint32_t edge, SkyStar *stars, int most) {
  static const uint32_t BAND[] = {0x090b28, 0x0d1034, 0x121542, 0x191a51, 0x221f61, 0x2e2672, 0x3f3085, 0x573d98}; int n = 0; float h = H; (void)edge;
  for (int y = 0; y < H; y++) for (int x = 0; x < W; x++) { float u = x / h, v = y / h + .030f * sinf(u * 2.1f + 1) + .020f * sinf(u * 5.3f + 4); px[y * W + x] = hex(BAND[(int)clampf(v * 8.6f - .4f, 0, 7)]); }
  // 달과 달무리: 고래의 빛이 오는 쪽(오른쪽 위)
  float mx = W * .86f, my = h * .30f, r = fmaxf(6, h * .105f); static const uint32_t HALO[] = {0x171a4e, 0x20225f, 0x2c2c72}; for (int k = 0; k < 3; k++) { float q = r * (2.9f - .62f * k); for (int y = my - q; y <= my + q; y++) for (int x = mx - q; x <= mx + q; x++) if (hypotf(x + .5f - mx, y + .5f - my) <= q) put(px, W, H, x, y, hex(HALO[k]), 1); }
  for (int y = my - r - 1; y <= my + r + 1; y++) for (int x = mx - r - 1; x <= mx + r + 1; x++) { float a = (x + .5f - mx) / r, b = (y + .5f - my) / r, d = a * a + b * b; if (d > 1) continue; float t = a * .5f - b * .6f; uint32_t c = t > .28f ? 0xfffbe6 : t > -.30f ? 0xffeeb8 : 0xf4cf9a; static const float PIT[5][3] = {{-.30f, .18f, .20f}, {.22f, .42f, .15f}, {.05f, -.28f, .13f}, {-.48f, -.30f, .11f}, {.52f, -.02f, .09f}}; for (int k = 0; k < 5; k++) if (hypotf(a - PIT[k][0], b - PIT[k][1]) < PIT[k][2]) c = t > -.1f ? 0xf6d7a0 : 0xe4b486; put(px, W, H, x, y, hex(c), 1); }
  // 멀리 있는 잔별
  static const uint32_t INK[] = {0xffffff, 0xbcd0ff, 0xffe3b4, 0xffcdf0, 0x9fb4ff}; int many = W * H / 290;
  for (int i = 0; i < many; i++) { int x = rnd(i, 1) * W, y = powf(rnd(i, 2), 1.25f) * h * .80f; if (hypotf(x - mx, y - my) < r * 2.9f) continue; float k = rnd(i, 3); if (k < .62f) put(px, W, H, x, y, hex(k < .4f ? 0x4a52a4 : 0x7380d0), 1); else if (n < most) stars[n++] = (SkyStar){x, y, k > .975f ? 2 : k > .90f ? 1 : 0, rnd(i, 4), hex(INK[(int)(rnd(i, 5) * 5)])}; }
  // 별자리: 고래 양옆 빈 하늘에
  struct { int f; float x, y, w, h; } seat[] = {{0, .055f, .20f, 1.02f, .36f}, {1, .255f, .10f, .46f, .20f}, {2, .948f, .20f, .27f, .36f}, {3, .735f, .08f, .44f, .32f}};
  for (int s = 0; s < 4; s++) { const Figure *f = &FIGURES[seat[s].f]; float w = seat[s].w * h, x = seat[s].x * W, y = seat[s].y * h; if (seat[s].f == 2) x = fminf(x, W - w - h * .06f); if (W < h * 3.4f && s != 0) continue;
    for (int i = 0; i < f->t; i++) { const float *a = f->p[f->tie[i][0]], *b = f->p[f->tie[i][1]]; tie(px, W, H, x + a[0] * w, y + a[1] * seat[s].h * h, x + b[0] * w, y + b[1] * seat[s].h * h, hex(0x39418f)); }
    for (int i = 0; i < f->n && n < most; i++) stars[n++] = (SkyStar){x + f->p[i][0] * w, y + f->p[i][1] * seat[s].h * h, i % 3 == 0 ? 2 : 1, 1, hex(0xbcd0ff)}; }
  // 뒤 구름 두 겹
  Layer back = {h * .88f, h * .27f, h * 1.15f, 7, {0x7358b2, 0x51409a, 0x43348a, 0x3c2e80, 0x3f3086}}, middle = {h * .95f, h * .21f, h * .90f, 23, {0xa48cdc, 0x7462c0, 0x5a4aaa, 0x4d3f9c, 0x50429f}}; bank(px, W, H, &back); bank(px, W, H, &middle);
  int keep = 0; for (int i = 0; i < n; i++) if (stars[i].y < h * .60f) stars[keep++] = stars[i]; return keep;
}
