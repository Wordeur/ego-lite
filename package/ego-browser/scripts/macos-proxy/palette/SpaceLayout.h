#pragma once
#include <math.h>
#include <stdbool.h>

// Coordinates in window points, top left origin. The caption sits directly
// below the thumbnail. Stay away from its upper corners and profile menu.
typedef struct { double x, y, w, h; } Caption;
typedef struct { double x, y; } CardPoint;

static inline Caption fromVision(double x, double y, double w, double h, double width, double height) {
    return (Caption){x * width, (1 - y - h) * height, w * width, h * height};
}

static inline bool overviewHeading(Caption c, double width) {
    return c.y >= 0 && c.y + c.h <= 80 && c.h >= 6 && c.h <= 32 &&
           fabs(c.x + c.w / 2 - width / 2) <= width * .12;
}

static inline bool cardPoint(Caption c, double width, double height, CardPoint *point) {
    if (c.h < 6 || c.h > 30 || c.w < 3 || c.x < 8 || c.x + c.w > width - 8 ||
        c.y < 115 || c.y + c.h > height || c.w > width * .65) return false;
    *point = (CardPoint){c.x + fmin(70, fmax(20, c.w / 2)), c.y - fmax(36, 3 * c.h)};
    return point->x < width - 20 && point->y > 65;
}

static inline bool sameCard(CardPoint a, CardPoint b) {
    return fabs(a.x - b.x) <= 4 && fabs(a.y - b.y) <= 4;
}
