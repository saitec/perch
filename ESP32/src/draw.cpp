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
    return lay(words, font(.042f), int(screen.tall * .24f), int(screen.tall * .80f), true, 1, nullptr);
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
        for (; part > .036f; part *= .85f) if (lay(words, font(part), int(top), int(bottom), true, ink, &rows)) return;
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

void Draw::lines(uint16_t *out, int top, int count, bool isSwapped) const {
    static const uint8_t GRAIN[4][4] = { { 0, 8, 2, 10 }, { 12, 4, 14, 6 }, { 3, 11, 1, 9 }, { 15, 7, 13, 5 } };
    const int wide = screen.wide;
    const float half = petals * breath / 2, zoom = side / (2 * half), c = std::cos(turn) * zoom, s = std::sin(turn) * zoom;
    const float cx = wide / 2.f, cy = screen.tall / 2.f, edge = std::min(cx, cy);
    const bool isLit = look.mood == Mood::working || look.mood == Mood::asking || look.mood == Mood::hearing;
    const float light = isLit ? .55f + .25f * std::sin(now / 500.f) : 0;
    const float washX = cx, washY = screen.tall * .88f, wash = held * std::sqrt(cx * cx + washY * washY) * 1.02f;
    static thread_local std::vector<uint8_t> row;
    row.resize(wide * 3);
    for (int y = top; y < top + count; y++) {
        Ink base = sky(float(y) / screen.tall, look.mood);
        for (int x = 0; x < wide; x++) {
            float r = base.r, g = base.g, b = base.b, dx = x + .5f - cx, dy = y + .5f - cy;
            // Light around the edge, as on the Mac.
            if (light > 0) {
                float far = screen.isRound ? edge - std::sqrt(dx * dx + dy * dy) : std::min(std::min(x, wide - 1 - x), std::min(y, screen.tall - 1 - y)), glow = edge * .22f;
                if (far < glow) { float much = 1 - std::max(far, 0.f) / glow; much = much * much * light; r += (255 - r) * much; g += (250 - g) * much; b += (255 - b) * much; }
            }
            // The gray that grows while you hold. Under the words, so you read on.
            if (wash > 0) {
                float wx = x - washX, wy = y - washY, far = wx * wx + wy * wy;
                if (far < wash * wash) { float deep = std::sqrt(far) / screen.tall; r = 109 - 92 * std::min(deep, 1.f); g = 114 - 95 * std::min(deep, 1.f); b = 128 - 104 * std::min(deep, 1.f); }
            }
            float py = y + .5f - middle;
            if (std::fabs(dx) < half * 1.42f && std::fabs(py) < half * 1.42f) {
                float u = dx * c + py * s + side / 2.f - .5f, v = -dx * s + py * c + side / 2.f - .5f;
                int ux = int(std::floor(u)), vy = int(std::floor(v));
                if (ux >= 0 && vy >= 0 && ux < side - 1 && vy < side - 1) {
                    float fx = u - ux, fy = v - vy, all[4] = { 0, 0, 0, 0 };
                    for (int corner = 0; corner < 4; corner++) {
                        const uint8_t *dot = bloom + ((vy + corner / 2) * side + ux + corner % 2) * 4;
                        float much = (corner % 2 ? fx : 1 - fx) * (corner / 2 ? fy : 1 - fy) * dot[3] / 255.f;
                        (all[0] += dot[0] * much, all[1] += dot[1] * much, all[2] += dot[2] * much, all[3] += much);
                    }
                    if (look.mood == Mood::away) { float gray = (all[0] + all[1] + all[2]) / 3; for (int one = 0; one < 3; one++) all[one] = (all[one] + gray * 2) / 3 * .8f; }
                    // Warm when it asks: red and blue change places.
                    if (look.mood == Mood::asking) std::swap(all[0], all[2]);
                    (r = r * (1 - all[3]) + all[0], g = g * (1 - all[3]) + all[1], b = b * (1 - all[3]) + all[2]);
                }
            }
            (row[x * 3] = std::min(r, 255.f), row[x * 3 + 1] = std::min(g, 255.f), row[x * 3 + 2] = std::min(b, 255.f));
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
                    int much = int((spot % 2 ? pair & 15 : pair >> 4) * 17 * one.ink);
                    for (int c = 0; c < 3; c++) row[x * 3 + c] += (255 - row[x * 3 + c]) * much / 255;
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
