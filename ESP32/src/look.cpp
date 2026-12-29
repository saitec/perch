// SPDX-License-Identifier: GPL-3.0-or-later

#include "look.h"
#include <algorithm>

namespace perch {
Look look(const Link &link, const Local &local) {
    Look out;
    const News &news = link.news;
    if (link.status == Status::none || link.status == Status::refused) { out.say = "Plug me in"; return out; }
    if (link.status != Status::on) { out.say = !local.hasWifi ? "No Wi-Fi" : link.status == Status::away ? "No Mac" : "Looking"; return out; }
    if (local.isTalking) { out.mood = Mood::hearing; out.say = "Listening"; out.whole = news.hearing; out.hold = Hold::talk; return out; }
    if (news.hasCard) {
        out.mood = Mood::asking;
        out.about = news.card.id;
        out.tap = Tap::no;
        out.whole = news.card.title + (news.card.detail.empty() ? "" : "\n" + news.card.detail);
        // Half a command is no command. Then the Mac shows it.
        bool isWhole = local.hasScreen && out.whole.find("…") == std::string::npos && local.fits && local.fits(out.whole);
        if (isWhole) { out.hold = Hold::yes; out.hint = "Hold yes · Tap no"; } else { out.say = "Look at your Mac"; out.whole = ""; out.hint = "Tap no"; }
        return out;
    }
    if (news.hasTurn && news.turn.id != local.dismissed) {
        const Turn &turn = news.turn;
        out.about = turn.id;
        if (turn.state == "working") { out.mood = Mood::working; out.say = turn.step.empty() ? "On it" : turn.step; out.hold = Hold::stop; out.hint = "Hold to stop"; return out; }
        auto gap = turn.more.find("\n\n");
        out.mood = turn.state == "failed" ? Mood::failed : Mood::done;
        out.say = turn.more.substr(0, gap);
        if (gap != std::string::npos) out.whole = turn.more.substr(gap + 2);
        out.hold = Hold::talk;
        out.tap = Tap::dismiss;
        return out;
    }
    out.mood = Mood::idle;
    out.say = "Hold to talk";
    out.hold = Hold::talk;
    return out;
}

Finger::Does Finger::step(bool isDown, uint32_t now, const Look &look) {
    if (isDown && !was) { (was = true, isSpent = false, since = now, first = look, about = look.about); return Does::nothing; }
    if (!isDown && !was) return Does::nothing;
    uint32_t long_ = now - since;
    if (isTalking) {
        if (isDown && long_ < LONGEST) return Does::nothing;
        // Held far too long: something lies on it. Let go before the next one.
        (isTalking = false, was = isDown, isSpent = true);
        return Does::heard;
    }
    // A question that came while the finger was already there isn't what it meant.
    if (first.hold != look.hold || first.tap != look.tap || first.about != look.about) isSpent = true;
    if (!isDown) {
        was = false;
        if (isSpent || long_ >= TAP) return Does::nothing;
        return first.tap == Tap::no ? Does::no : first.tap == Tap::dismiss ? Does::dismiss : Does::nothing;
    }
    if (isSpent) return Does::nothing;
    if (first.hold == Hold::talk && long_ >= TALK) { isTalking = true; return Does::talk; }
    if (first.hold == Hold::yes && long_ >= YES) { isSpent = true; return Does::yes; }
    if (first.hold == Hold::stop && long_ >= STOP) { isSpent = true; return Does::stop; }
    return Does::nothing;
}
float Finger::full(uint32_t now) const {
    if (!was || isSpent || isTalking) return 0;
    uint32_t all = first.hold == Hold::yes ? YES : first.hold == Hold::stop ? STOP : 0;
    return all ? std::min(1.f, float(now - since) / all) : 0;
}
}
