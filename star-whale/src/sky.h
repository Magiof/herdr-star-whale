// 별고래 뒤의 하늘: 번짐 없는 색 면, 별자리, 달, 뭉게구름. 모두 도트 한 칸 단위로 그린다.
#include <stdint.h>
typedef struct { int x, y, kind; float phase; uint32_t color; } SkyStar;      // 반짝이는 별: 자리, 크기(0 점, 1 십자, 2 큰 십자), 박자
/// px에 W×H 점의 하늘을 그리고(0xAABBGGRR), 반짝일 별을 stars에 적어 개수를 돌려준다.
int sky_draw(uint32_t *px, int W, int H, uint32_t edge, SkyStar *stars, int most);
/// 별 하나를 찍는다. power 0…1
void star_draw(uint32_t *px, int W, int H, int x, int y, int kind, float power, uint32_t color);
/// 앞 구름 띠를 색 번호로 그린다(0은 투명). dots는 (W+CLOUD_LOOP)×H, 양 끝이 이어진다. full은 칸 전체 높이. ink에 색을 적고 색 수를 돌려준다.
int cloud_strip(uint8_t *dots, int W, int H, int full, uint32_t *ink);
#define CLOUD_LOOP 40
static inline uint32_t hex(uint32_t c) { return 0xff000000u | (c & 255) << 16 | (c & 0xff00) | c >> 16; }
