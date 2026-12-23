// 점 그림을 키워 PNG로 싸는 도구
#include <stdint.h>
/// 색 번호 그림(0번은 투명)을 S배로 키워 싼다. 결과 길이를 돌려준다(자리가 모자라면 0).
long pack_dots(const uint8_t *dots, int stride, int w, int h, int S, const uint32_t *ink, int inks, uint8_t *out, long room);
/// 온색 그림을 S배로 키워 가로 W, 세로 H 픽셀로 잘라 싼다.
long pack_color(const uint32_t *px, int stride, int W, int H, int S, uint8_t *out, long room);
/// 빈칸이 아닌 점을 모두 품는 네모. 없으면 0
int dots_box(const uint8_t *dots, int w, int h, int *x0, int *y0, int *x1, int *y1);
