// SPDX-License-Identifier: GPL-3.0-or-later

#include "draw.h"
#include <algorithm>
#include <cmath>
#include <cstring>

namespace perch {
static uint16_t two(const uint8_t *at) { return at[0] | at[1] << 8; }
static uint32_t four(const uint8_t *at) { return two(at) | uint32_t(two(at + 2)) << 16; }

Draw::Draw(const uint8_t *art, size_t size, Screen screen) : screen(screen) {
    if (size < 8 || memcmp(art, "PRCH", 4)) return;
    const uint8_t *at = art + 8;
    for (int left = two(art + 4); left > 0; left--) {
        Font one;
        (one.size = two(at), one.line = two(at + 2), one.count = two(at + 4), one.rise = two(at + 6));
        one.table = at + 12;
        one.dots = one.table + one.count * 16;
        at = one.dots + (four(at + 8) + 3) / 4 * 4;
        fonts.push_back(one);
    }
    side = two(art + 6);
    if (at + side * side * 4 == art + size) bloom = at;
}

// MARK: Words

static uint32_t next(const std::string &words, size_t &at) {
    uint8_t one = words[at++];
    int more = one >= 0xF0 ? 3 : one >= 0xE0 ? 2 : one >= 0xC0 ? 1 : 0;
    uint32_t code = more == 3 ? one & 7 : more == 2 ? one & 15 : more == 1 ? one & 31 : one;
    while (more-- > 0 && at < words.size()) code = code << 6 | (words[at++] & 63);
    return code;
}
const uint8_t *Draw::letter(const Font &font, uint32_t code) const {
    int low = 0, high = font.count - 1;
    while (low <= high) {
        int half = (low + high) / 2;
        const uint8_t *one = font.table + half * 16;
        uint32_t its = four(one);
        if (its == code) return one;
        if (its < code) low = half + 1; else high = half - 1;
    }
    return nullptr;
}
int Draw::width(const Font &font, const std::string &words) const {
    int all = 0;
    for (size_t at = 0; at < words.size();) { auto one = letter(font, next(words, at)); all += one ? one[12] : font.size / 2; }
    return all;
}
/// The font nearest to a part of the screen's height.
const Draw::Font &Draw::font(float part) const {
    float want = part * std::min(screen.tall, screen.wide);
    const Font *best = &fonts.front();
    for (auto &one : fonts) if (one.size <= want * 1.12f) best = &one;
    return *best;
}
/// How wide a line may be here. A round screen has less at the top and the bottom.
int Draw::room(int y, int tall) const {
    if (!screen.isRound) return screen.wide - screen.wide / 12;
    float r = screen.tall / 2.f, far = std::max(std::fabs(y - r), std::fabs(y + tall - r)) + screen.tall * .02f;
    return far >= r ? 0 : int(2 * std::sqrt(r * r - far * far) * .94f);
}
bool Draw::lay(const std::string &words, const Font &font, int top, int bottom, bool isMiddle, float ink, std::vector<Row> *out) const {
    int most = (bottom - top) / font.line;
    // Try few lines first: on a round screen, how many there are decides how wide each may be.
    for (int count = 1; count <= most; count++) {
        int start = isMiddle ? top + (bottom - top - count * font.line) / 2 : top;
        std::vector<Row> rows;
        size_t at = 0;
        bool isMissing = false;
        for (int line = 0; line < count && at < words.size(); line++) {
            int y = start + line * font.line, wide = room(y, font.line), used = 0;
            size_t from = at, gap = std::string::npos, stop = at;
            while (stop < words.size()) {
                size_t after = stop;
                uint32_t code = next(words, after);
                if (code == '\n') break;
                auto one = letter(font, code);
                if (!one) isMissing = true;
                used += one ? one[12] : font.size / 2;
                if (used > wide) break;
                if (code == ' ') gap = stop;
                stop = after;
            }
            size_t end = stop, go = stop;
            if (stop < words.size() && words[stop] == '\n') go = stop + 1;
            else if (stop < words.size() && words[stop] == ' ') go = stop + 1;
            else if (stop < words.size() && gap != std::string::npos) (end = gap, go = gap + 1);
            else if (stop < words.size() && stop == from) return false;
            std::string piece = words.substr(from, end - from);
            rows.push_back({ &font, piece, (screen.wide - width(font, piece)) / 2, y, ink });
            at = go;
        }
        if (at >= words.size()) { if (out) out->insert(out->end(), rows.begin(), rows.end()); return !isMissing; }
    }
    return false;
}
bool Draw::fits(const std::string &words) const {
    if (!isReady()) return false;
    return lay(words, font(.05f), int(screen.tall * .24f), int(screen.tall * .80f), true, 1, nullptr);
}

// MARK: The picture

void Draw::begin(const Look &look, uint32_t now, float held) {
    (this->look = look, this->now = now, this->held = held);
    rows.clear();
    float tall = screen.tall, least = std::min(screen.tall, screen.wide);
    bool isFlat = screen.wide > screen.tall * 5 / 4, isRest = look.mood == Mood::idle || look.mood == Mood::away || look.mood == Mood::working || (look.whole.empty() && look.mood != Mood::asking);
    petals = isRest ? least * .56f : least * .2f;
    middle = isRest ? int(tall * (isFlat ? .36f : .38f)) : int(tall * .13f);
    breath = 1 + .025f * std::sin(now / 900.f) + (look.mood == Mood::hearing ? .05f * std::sin(now / 130.f) : 0);
    turn = look.mood == Mood::working ? now / 1400.f : 0;
    int foot = int(tall * (look.hint.empty() ? .96f : .84f));
    if (!look.hint.empty()) for (float part = .075f; part > .03f && !lay(look.hint, font(part), int(tall * (screen.isRound ? .81f : .84f)), int(tall * .98f), false, .85f, &rows); part *= .85f) {}
    // Big words when they're few, smaller ones until all of them fit.
    auto put = [&](const std::string &words, float part, float top, float bottom, float ink) {
        for (; part > .045f; part *= .85f) if (lay(words, font(part), int(top), int(bottom), true, ink, &rows)) return;
        // Not all of it fits: as much as does. Never for a question, which is asked about first.
        std::string less = words;
        while (less.size() > 4) {
            less.resize(less.size() * 9 / 10);
            while (!less.empty() && (less.back() & 0xC0) == 0x80) less.pop_back();
            if (!less.empty() && (less.back() & 0x80)) less.pop_back();
            if (lay(less + "…", fonts[0], int(top), int(bottom), true, ink, &rows)) return;
        }
    };
    if (isRest) return put(look.say, .15f, tall * .64f, foot, 1);
    if (look.mood == Mood::asking) { if (look.whole.empty()) put(look.say, .15f, tall * .26f, foot, 1); else put(look.whole, .11f, tall * .24f, tall * .80f, 1); return; }
    if (look.mood == Mood::hearing) return put(look.whole, .15f, tall * .26f, foot, 1);
    put(look.say, .15f, tall * .24f, tall * .46f, 1);
    put(look.whole, .085f, tall * .46f, foot, .92f);
}

std::pair<int, int> Draw::moving() const { return { std::max(0, int(middle - petals * .56f)), std::min(screen.tall, int(middle + petals * .56f) + 2) }; }

struct Ink { float r, g, b; };
static Ink mix(Ink a, Ink b, float much) { return { a.r + (b.r - a.r) * much, a.g + (b.g - a.g) * much, a.b + (b.b - a.b) * much }; }
/// The sky of Web/public/sky.js, from top to bottom.
static Ink sky(float at, Mood mood) {
    static const Ink day[] = { { 26, 89, 222 }, { 43, 133, 242 }, { 48, 156, 247 }, { 92, 204, 255 } }, dusk[] = { { 102, 82, 230 }, { 219, 92, 148 }, { 242, 128, 117 }, { 255, 176, 128 } };
    const Ink *ink = mood == Mood::asking ? dusk : day;
    Ink out = at < .45f ? mix(ink[0], ink[1], at / .45f) : at < .75f ? mix(ink[1], ink[2], (at - .45f) / .3f) : mix(ink[2], ink[3], (at - .75f) / .25f);
    if (mood == Mood::away) out = mix(out, { 16, 24, 52 }, .62f);
    if (mood == Mood::failed) out = mix(out, { 60, 40, 90 }, .5f);
    return out;
}

/// One colour over another. `much` is 0 to 256.
static inline void cover(uint8_t *dot, int r, int g, int b, int much) { dot[0] += (r - dot[0]) * much >> 8; dot[1] += (g - dot[1]) * much >> 8; dot[2] += (b - dot[2]) * much >> 8; }

void Draw::lines(uint16_t *out, int top, int count, bool isSwapped) const {
    static const uint8_t GRAIN[4][4] = { { 0, 8, 2, 10 }, { 12, 4, 14, 6 }, { 3, 11, 1, 9 }, { 15, 7, 13, 5 } };
    const int wide = screen.wide, tall = screen.tall;
    const float half = petals * breath / 2, reach = half * (turn ? 1.42f : 1.f), zoom = side / (2 * half), c = std::cos(turn) * zoom, s = std::sin(turn) * zoom;
    const float cx = wide / 2.f, cy = tall / 2.f, edge = std::min(cx, cy), glow = edge * .22f;
    const bool isLit = look.mood == Mood::working || look.mood == Mood::asking || look.mood == Mood::hearing;
    const float light = isLit ? .55f + .25f * std::sin(now / 500.f) : 0;
    const float washY = tall * .88f, wash = held * std::sqrt(cx * cx + washY * washY) * 1.02f;
    row.resize(wide * 3);
    // Every pixel costs time on a small chip, so each part only visits its own.
    for (int y = top; y < top + count; y++) {
        const Ink base = sky(float(y) / tall, look.mood);
        for (int x = 0; x < wide; x++) (row[x * 3] = base.r, row[x * 3 + 1] = base.g, row[x * 3 + 2] = base.b);
        const float dy = y + .5f - cy;
        // Light around the edge, as on the Mac.
        if (light > 0) {
            auto shine = [&](int x, float far) { if (far < glow) { float much = 1 - std::max(far, 0.f) / glow; cover(&row[x * 3], 255, 250, 255, int(much * much * light * 256)); } };
            if (screen.isRound) {
                float inner = edge - glow, across = std::fabs(dy) < inner ? std::sqrt(inner * inner - dy * dy) : 0;
                for (int x = 0; x < std::min<int>(cx - across + 1, (wide + 1) / 2); x++) { float dx = x + .5f - cx, far = edge - std::sqrt(dx * dx + dy * dy); shine(x, far); if (wide - 1 - x != x) shine(wide - 1 - x, far); }
            } else {
                int near = std::min(y, tall - 1 - y);
                for (int x = 0; x < (near < glow ? (wide + 1) / 2 : std::min<int>(glow + 1, wide / 2)); x++) { float far = std::min(x, near); shine(x, far); if (wide - 1 - x != x) shine(wide - 1 - x, far); }
            }
        }
        // The gray that grows while you hold. Under the words, so you read on.
        if (float wy = y - washY; wash > std::fabs(wy)) {
            float across = std::sqrt(wash * wash - wy * wy);
            for (int x = std::max(0, int(cx - across)); x < std::min<int>(wide, cx + across); x++) {
                int deep = std::min(256, int((x - cx) * (x - cx) + wy * wy) / std::max(1, tall * tall / 256));
                (row[x * 3] = 104 - (84 * deep >> 8), row[x * 3 + 1] = 109 - (87 * deep >> 8), row[x * 3 + 2] = 123 - (96 * deep >> 8));
            }
        }
        // The petals, turned and breathing.
        if (float py = y + .5f - middle; std::fabs(py) < reach) {
            int from = std::max(0, int(cx - reach)), to = std::min<int>(wide, cx + reach + 1), stepU = int(c * 65536), stepV = int(-s * 65536);
            float dx = from + .5f - cx;
            int u = int((dx * c + py * s + side / 2.f - .5f) * 65536), v = int((-dx * s + py * c + side / 2.f - .5f) * 65536);
            for (int x = from; x < to; x++, u += stepU, v += stepV) {
                int ux = u >> 16, vy = v >> 16;
                if (ux < 0 || vy < 0 || ux >= side - 1 || vy >= side - 1) continue;
                const uint8_t *dot = bloom + (vy * side + ux) * 4, *under = dot + side * 4;
                int fx = u >> 8 & 255, fy = v >> 8 & 255, much[4] = { (256 - fx) * (256 - fy), fx * (256 - fy), (256 - fx) * fy, fx * fy };
                const uint8_t *corner[4] = { dot, dot + 4, under, under + 4 };
                uint32_t r = 0, g = 0, b = 0, a = 0;
                for (int one = 0; one < 4; one++) { uint32_t part = (uint32_t(much[one]) >> 4) * corner[one][3] >> 8; (r += corner[one][0] * part, g += corner[one][1] * part, b += corner[one][2] * part, a += part); }
                if (!a) continue;
                (r /= a, g /= a, b /= a);
                if (look.mood == Mood::away) { uint32_t gray = (r + g + b) / 3; (r = (r + gray * 2) * 4 / 15, g = (g + gray * 2) * 4 / 15, b = (b + gray * 2) * 4 / 15); }
                // Warm when it asks: red and blue change places.
                if (look.mood == Mood::asking) std::swap(r, b);
                cover(&row[x * 3], r, g, b, std::min<int>(256, (a + 8) >> 4));
            }
        }
        for (auto &one : rows) {
            int line = y - one.y;
            if (line < 0 || line >= one.font->line + 4) continue;
            int at = one.x;
            for (size_t in = 0; in < one.words.size();) {
                auto shape = letter(*one.font, next(one.words, in));
                if (!shape) { at += one.font->size / 2; continue; }
                int left = int8_t(shape[8]), up = int8_t(shape[9]), w = shape[10], h = shape[11], dy = line - up;
                if (dy >= 0 && dy < h) for (int dx = 0; dx < w; dx++) {
                    int x = at + left + dx, spot = dy * w + dx;
                    if (x < 0 || x >= wide) continue;
                    uint8_t pair = one.font->dots[four(shape + 4) + spot / 2];
                    if (int much = (spot % 2 ? pair & 15 : pair >> 4) * int(17.1f * one.ink)) cover(&row[x * 3], 255, 255, 255, much);
                }
                at += shape[12];
            }
        }
        uint16_t *to = out + (y - top) * wide;
        for (int x = 0; x < wide; x++) {
            // A little grain hides the steps between so few colours.
            int grain = GRAIN[y & 3][x & 3], r = std::min(255, row[x * 3] + grain / 2), g = std::min(255, row[x * 3 + 1] + grain / 4), b = std::min(255, row[x * 3 + 2] + grain / 2);
            uint16_t dot = (r >> 3) << 11 | (g >> 2) << 5 | b >> 3;
            to[x] = isSwapped ? uint16_t(dot << 8 | dot >> 8) : dot;
        }
    }
}
}
