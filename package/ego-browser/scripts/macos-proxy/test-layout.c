// cc -std=c11 test-layout.c -lm -o /tmp/test-layout && /tmp/test-layout
#include "palette/SpaceLayout.h"
#include <assert.h>

int main(void) {
    // Measurements from the 4-Space overview in ego-lite 0.6.6.28.
    const double w = 880, h = 574;
    assert(overviewHeading((Caption){413,16,42,10}, w));
    assert(!overviewHeading((Caption){8,16,42,10}, w));
    assert(!overviewHeading((Caption){413,210,42,10}, w));
    Caption design = fromVision(605/w, (h-233)/h, 26/w, 8/h, w, h);
    CardPoint a, b;
    assert(cardPoint(design,w,h,&a));
    assert(a.x > 592 && a.x < 840 && a.y > 55 && a.y < 216);
    assert(cardPoint((Caption){94,440,40,9},w,h,&b));
    assert(b.x > 40 && b.x < 285 && b.y > 274 && b.y < 431);
    assert(!sameCard(a,b));
    assert(sameCard(a,(CardPoint){a.x+1,a.y-2}));
    assert(!cardPoint((Caption){1,2,12,10},w,h,&a));
    assert(!cardPoint((Caption){100,200,40,4},w,h,&a));
    assert(!cardPoint((Caption){860,200,80,10},w,h,&a));
    assert(!cardPoint((Caption){100,570,40,10},w,h,&a));
}
