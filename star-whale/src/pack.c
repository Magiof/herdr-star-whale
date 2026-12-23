#include "pack.h"
#include <stdlib.h>
#include <string.h>
#include <zlib.h>
static uint8_t *put32(uint8_t *p, uint32_t v) { p[0] = v >> 24; p[1] = v >> 16; p[2] = v >> 8; p[3] = v; return p + 4; }
static uint8_t *chunk(uint8_t *p, const char *type, const uint8_t *d, uint32_t n) { p = put32(p, n); uint8_t *from = p; memcpy(p, type, 4); if (n && d) memcpy(p + 4, d, n); p += 4 + n; return put32(p, crc32(0, from, 4 + n)); }
typedef struct { uint8_t *p, *size; z_stream z; } Png;
static void open_png(Png *g, uint8_t *out, long room, int W, int H, int type) {
  memcpy(out, "\x89PNG\r\n\x1a\n", 8); uint8_t d[13]; put32(d, W); put32(d + 4, H); d[8] = 8; d[9] = type; d[10] = d[11] = d[12] = 0; g->p = chunk(out + 8, "IHDR", d, 13); (void)room;
}
static void open_data(Png *g, uint8_t *out, long room) { g->size = g->p; memcpy(g->p + 4, "IDAT", 4); memset(&g->z, 0, sizeof(g->z)); deflateInit(&g->z, 5); g->z.next_out = g->p + 8; g->z.avail_out = (uInt)(room - (g->p + 8 - out) - 32); }
static void add(Png *g, uint8_t *row, long n) { g->z.next_in = row; g->z.avail_in = (uInt)n; deflate(&g->z, Z_NO_FLUSH); }
static long close_png(Png *g, uint8_t *out) {
  int ok = deflate(&g->z, Z_FINISH) == Z_STREAM_END; uint32_t n = (uint32_t)(g->z.next_out - (g->size + 8)); deflateEnd(&g->z); if (!ok) return 0;
  put32(g->size, n); uint8_t *p = put32(g->size + 8 + n, crc32(0, g->size + 4, n + 4)); return chunk(p, "IEND", 0, 0) - out;
}
long pack_dots(const uint8_t *dots, int stride, int w, int h, int S, const uint32_t *ink, int inks, uint8_t *out, long room) {
  Png g; open_png(&g, out, room, w * S, h * S, 3); uint8_t pal[768], clear = 0; for (int i = 0; i < inks; i++) { pal[i * 3] = ink[i]; pal[i * 3 + 1] = ink[i] >> 8; pal[i * 3 + 2] = ink[i] >> 16; }
  g.p = chunk(g.p, "PLTE", pal, inks * 3); g.p = chunk(g.p, "tRNS", &clear, 1); open_data(&g, out, room);
  long n = (long)w * S + 1; uint8_t *row = malloc(n), *same = calloc(n, 1); same[0] = 2; row[0] = 0;      // 같은 줄은 '위와 같음'으로 적는다
  for (int y = 0; y < h; y++) { uint8_t *q = row + 1; const uint8_t *d = dots + (long)y * stride; for (int x = 0; x < w; x++, q += S) memset(q, d[x], S); add(&g, row, n); for (int k = 1; k < S; k++) add(&g, same, n); }
  free(row); free(same); return close_png(&g, out);
}
long pack_color(const uint32_t *px, int stride, int W, int H, int S, uint8_t *out, long room) {
  Png g; open_png(&g, out, room, W, H, 2); open_data(&g, out, room); long n = (long)W * 3 + 1; uint8_t *row = malloc(n), *same = calloc(n, 1); same[0] = 2; row[0] = 0;
  for (int y = 0; y < H; y++) { if (y % S) { add(&g, same, n); continue; } uint8_t *q = row + 1; const uint32_t *d = px + (long)(y / S) * stride; for (int x = 0; x < W; x++, q += 3) { uint32_t c = d[x / S]; q[0] = c; q[1] = c >> 8; q[2] = c >> 16; } add(&g, row, n); }
  free(row); free(same); return close_png(&g, out);
}
int dots_box(const uint8_t *d, int w, int h, int *x0, int *y0, int *x1, int *y1) {
  *x0 = w; *y0 = h; *x1 = *y1 = 0; for (int y = 0; y < h; y++, d += w) { int a = 0, b = w; while (a < w && !d[a]) a++; if (a == w) continue; while (!d[b - 1]) b--; if (a < *x0) *x0 = a; if (b > *x1) *x1 = b; if (y < *y0) *y0 = y; *y1 = y + 1; } return *x1 > *x0;
}
