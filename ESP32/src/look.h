// SPDX-License-Identifier: GPL-3.0-or-later
//
//  One look at everything: what it says and what holding does. The whole device
//  is one button. Hold it for what it says, tap it to send that away. A yes is
//  only ever held, and only when every word of the question fits on the screen.

#pragma once
#include "link.h"

namespace perch {
enum class Mood { away, idle, hearing, working, asking, done, failed };
enum class Hold { none, talk, yes, stop };
enum class Tap { none, no, dismiss };

struct Look {
    Mood mood = Mood::away;
    /// Four words at most, and what's behind them.
    std::string say, whole, hint;
    /// Which question or job this is about.
    std::string about;
    Hold hold = Hold::none;
    Tap tap = Tap::none;
};

/// What the device knows besides the Mac's news.
struct Local {
    bool hasScreen = true, hasWifi = true, isTalking = false;
    std::string dismissed;
    /// Whether these words fit, every one of them, with letters the device has.
    std::function<bool(const std::string &)> fits;
};
Look look(const Link &link, const Local &local);

/// A finger, from down to up. What it does is decided by what was on show when it came down.
class Finger {
public:
    enum class Does { nothing, talk, heard, yes, no, stop, dismiss };
    static constexpr uint32_t TAP = 350, TALK = 250, YES = 1300, STOP = 900, LONGEST = 60000;
    /// Call it all the time. Returns what just happened.
    Does step(bool isDown, uint32_t now, const Look &look);
    /// How far a hold has come, 0 to 1. What fills the screen.
    float full(uint32_t now) const;
    std::string about;
private:
    bool was = false, isTalking = false, isSpent = false;
    uint32_t since = 0;
    Look first;
};
}
