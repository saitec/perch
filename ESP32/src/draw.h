// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Draws a look, a few lines at a time, so a big screen needs little memory. It
//  fills plain RGB565 and knows no screen, so the checks draw the same pictures.

#pragma once
#include "look.h"

namespace perch {
struct Screen { int wide = 0, tall = 0; bool isRound = false; };

class Draw {
public:
    /// `art` is src/art.bin.
    Draw(const uint8_t *art, size_t size, Screen screen);
    const Screen screen;
    bool isReady() const { return bloom; }
    /// Whether all of these words fit on a question's screen.
    bool fits(const std::string &words) const;
    /// Before the first line of each picture. `held` is 0 to 1.
    void begin(const Look &look, uint32_t now, float held);
    /// The lines that change while nothing else does.
    std::pair<int, int> moving() const;
    /// `count` lines from `top`, `wide` pixels each.
    void lines(uint16_t *out, int top, int count, bool isSwapped = false) const;
private:
    struct Font { int size, line, rise, count; const uint8_t *table, *dots; };
    struct Row { const Font *font; std::string words; int x, y; float ink; };
    std::vector<Font> fonts;
    const uint8_t *bloom = nullptr;
    int side = 0;
    std::vector<Row> rows;
    mutable std::vector<uint8_t> row;
    Look look;
    uint32_t now = 0;
    float held = 0, petals = 0, turn = 0, breath = 1;
    int middle = 0;

    const uint8_t *letter(const Font &font, uint32_t code) const;
    int width(const Font &font, const std::string &words) const;
    int room(int y, int tall) const;
    /// Lays words out in a box. False when some are left over, or have a letter that's missing.
    bool lay(const std::string &words, const Font &font, int top, int bottom, bool isMiddle, float ink, std::vector<Row> *out) const;
    const Font &font(float part) const;
};
}
