// Core Text faces for Jeepney Jam's lettering on iOS (see ios_font.cr).
// Fonts are created at size 1, so metrics, advances and outlines are in ems.
#import <CoreText/CoreText.h>
#import <UIKit/UIKit.h>
#include <stdint.h>
#include <string.h>

typedef void (*JeepneyOutline)(void *, int32_t, float, float, float, float, float, float);
typedef struct { void *context; JeepneyOutline callback; } JeepneyOutlineSink;

void *jeepney_font_open(const char *name) {
    CTFontRef font = NULL;
    if (strcmp(name, ".system-black") == 0 || strcmp(name, ".system-heavy") == 0) {
        UIFontWeight weight = name[8] == 'b' ? UIFontWeightBlack : UIFontWeightHeavy;
        font = (__bridge_retained CTFontRef)[UIFont systemFontOfSize:1 weight:weight];
    } else {
        CFStringRef string = CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8);
        font = CTFontCreateWithName(string, 1, NULL);
        CFRelease(string);
        // Core Text substitutes a default face for unknown names.
        CFStringRef actual = CTFontCopyPostScriptName(font);
        CFStringRef wanted = CFStringCreateWithCString(NULL, name, kCFStringEncodingUTF8);
        bool match = CFStringCompare(actual, wanted, 0) == kCFCompareEqualTo;
        CFRelease(actual);
        CFRelease(wanted);
        if (!match) {
            CFRelease(font);
            font = NULL;
        }
    }
    return (void *)font;
}

void jeepney_font_metrics(void *font, float *ascent, float *descent, float *leading) {
    *ascent = (float)CTFontGetAscent((CTFontRef)font);
    *descent = (float)CTFontGetDescent((CTFontRef)font);
    *leading = (float)CTFontGetLeading((CTFontRef)font);
}

uint16_t jeepney_font_glyph(void *font, uint32_t codepoint, float *advance) {
    UniChar units[2];
    CFIndex count = 1;
    if (codepoint > 0xffff) {
        codepoint -= 0x10000;
        units[0] = (UniChar)(0xd800 + (codepoint >> 10));
        units[1] = (UniChar)(0xdc00 + (codepoint & 0x3ff));
        count = 2;
    } else {
        units[0] = (UniChar)codepoint;
    }
    CGGlyph glyphs[2] = {0, 0};
    if (!CTFontGetGlyphsForCharacters((CTFontRef)font, units, glyphs, count)) glyphs[0] = 0;
    CGSize size = CGSizeZero;
    CTFontGetAdvancesForGlyphs((CTFontRef)font, kCTFontOrientationHorizontal, glyphs, &size, 1);
    *advance = (float)size.width;
    return glyphs[0];
}

static void outlineElement(void *context, const CGPathElement *element) {
    const JeepneyOutlineSink *sink = context;
    CGPoint a = CGPointZero, b = CGPointZero, c = CGPointZero;
    switch (element->type) {
        case kCGPathElementAddCurveToPoint: c = element->points[2]; /* fall through */
        case kCGPathElementAddQuadCurveToPoint: b = element->points[1]; /* fall through */
        case kCGPathElementMoveToPoint:
        case kCGPathElementAddLineToPoint: a = element->points[0]; break;
        case kCGPathElementCloseSubpath: break;
    }
    // Garnet text paths are em-normalized with positive Y down.
    sink->callback(sink->context, element->type, a.x, -a.y, b.x, -b.y, c.x, -c.y);
}

void jeepney_font_outline(void *font, uint16_t glyph, void *context, JeepneyOutline callback) {
    CGPathRef path = CTFontCreatePathForGlyph((CTFontRef)font, glyph, NULL);
    if (!path) return;
    JeepneyOutlineSink sink = {context, callback};
    CGPathApply(path, &sink, outlineElement);
    CGPathRelease(path);
}
