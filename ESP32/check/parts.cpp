// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The parts by themselves: fingers, words, and rubbish from the network.

#include "../src/draw.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <psa/crypto.h>
#include <random>
using namespace perch;
using Does = Finger::Does;

static int failed = 0;
static void sure(bool fact, const char *words) { printf("  %s %s\n", fact ? "✓" : "✗", words); if (!fact) failed++; }

struct Script : Cable {
    Bytes in, out;
    bool open = false;
    bool call(const std::string &, int, bool) override { (open = true, out.clear()); return true; }
    bool isOpen() override { return open; }
    int read(uint8_t *to, size_t most) override { size_t count = std::min(most, in.size()); std::copy_n(in.begin(), count, to); in.erase(in.begin(), in.begin() + count); return int(count); }
    bool write(const uint8_t *data, size_t count) override { out.insert(out.end(), data, data + count); return open; }
    void hangUp() override { open = false; }
};

int main(int, char **words) {
    Script cable;
    std::mt19937 dice(7);
    Link link(cable, [](const Home &) {}, [&] { return uint32_t(dice()); });
    link.status = Status::on;
    Local local;
    local.fits = [](const std::string &) { return true; };
    auto run = [&](std::initializer_list<std::pair<int, bool>> times, uint32_t from) {
        // Down or up for so many milliseconds, looking every ten.
        Finger finger;
        std::vector<Does> all;
        uint32_t now = from;
        for (auto &[time, down] : times) for (int at = 0; at < time; at += 10, now += 10) { Look seen = look(link, local); Does one = finger.step(down, now, seen); if (one != Does::nothing) all.push_back(one); if (one == Does::talk) local.isTalking = true; if (one == Does::heard) local.isTalking = false; }
        return all;
    };
    using All = std::vector<Does>;
    puts("Fingers");
    sure(run({ { 100, true }, { 50, false } }, 0) == All{}, "A tap on an empty screen does nothing");
    sure(run({ { 800, true }, { 50, false } }, 0) == All{ Does::talk, Does::heard }, "Hold to talk, let go to send");
    sure(run({ { 70000, true }, { 50, false } }, 0) == All{ Does::talk, Does::heard }, "Something lying on it stops listening after a minute, once");
    link.news.hasCard = true;
    link.news.card = { "one", "Push?", "git push" };
    sure(run({ { 100, true }, { 50, false } }, 0) == All{ Does::no }, "A tap on a question is a no");
    sure(run({ { 900, true }, { 50, false } }, 0) == All{}, "Letting go too early is nothing");
    sure(run({ { 3000, true }, { 50, false } }, 0) == All{ Does::yes }, "A whole hold is one yes");
    sure(run({ { 2000, true }, { 50, false } }, 0xFFFFFF00u) == All{ Does::yes }, "Also when the clock starts over");
    {
        Finger finger;
        Look before = look(link, local);
        finger.step(true, 0, before);
        link.news.card.id = "two";
        bool got = false;
        for (uint32_t now = 10; now < 3000; now += 10) got |= finger.step(true, now, look(link, local)) != Does::nothing;
        sure(!got, "A question that changes under the finger gets no yes");
        link.news.hasCard = false;
        finger.step(false, 3100, look(link, local));
        finger.step(true, 3200, look(link, local));
        link.news.hasCard = true;
        got = false;
        for (uint32_t now = 3210; now < 6000; now += 10) got |= finger.step(true, now, look(link, local)) != Does::nothing;
        sure(!got, "Neither does one that comes while you hold");
    }
    local.fits = [](const std::string &) { return false; };
    sure(look(link, local).hold == Hold::none && run({ { 3000, true }, { 50, false } }, 0) == All{}, "What doesn't fit on the screen can't get a yes");
    local.fits = [](const std::string &) { return true; };
    local.hasScreen = false;
    sure(look(link, local).hold == Hold::none && look(link, local).tap == Tap::no, "Without a screen there's only a no");
    local.hasScreen = true;
    link.news.card.detail = "rm -rf ~/Do…";
    sure(look(link, local).hold == Hold::none, "A cut command can't get a yes");

    puts("Words");
    std::ifstream file(words[1], std::ios::binary);
    Bytes art((std::istreambuf_iterator<char>(file)), {});
    Draw draw(art.data(), art.size(), { 240, 240, true });
    sure(draw.isReady(), "The pictures are whole");
    sure(draw.fits("Push the branch?\ngit push -u origin fix-login"), "A short command fits");
    sure(!draw.fits(std::string(900, 'x')), "A long one doesn't");
    sure(!draw.fits("rm \xF0\x9F\x92\xA3") && !draw.fits("echo \xE2\x80\xAE" "abc") && !draw.fits("a\tb"), "Nor does a letter it can't draw, or one that turns words around");
    sure(!Draw(art.data(), art.size() - 9, { 240, 240, true }).isReady(), "Broken pictures are noticed");

    puts("Rubbish");
    std::vector<uint16_t> strip(240 * 24);
    for (int round = 0; round < 300; round++) {
        std::string some;
        for (int at = dice() % 300; at > 0; at--) some += char(dice());
        Look what;
        (what.mood = Mood(dice() % 7), what.say = some.substr(0, some.size() / 3), what.whole = some, what.hint = some.substr(0, 9));
        draw.fits(some);
        draw.begin(what, dice(), (dice() % 100) / 99.f);
        for (int top = 0; top < 240; top += 24) draw.lines(strip.data(), top, 24);
    }
    sure(true, "Any words can be drawn");
    Home home;
    (home.site = "https://example.com", home.room = std::string(64, 'a'), home.device = std::string(36, 'A'), home.key = Bytes(32, 7));
    int gotOn = 0;
    uint32_t now = 0;
    for (int round = 0; round < 4000; round++) {
        if (round % 10 == 0) link.pair(home);
        link.step(now += 200);
        std::string sent(cable.out.begin(), cable.out.end()), said;
        auto at = sent.find("Sec-WebSocket-Key: ");
        if (round % 3 && at != std::string::npos) {
            std::string all = sent.substr(at + 19, 24) + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
            uint8_t sum[20]; size_t made = 0;
            psa_hash_compute(PSA_ALG_SHA_1, (const uint8_t *)all.data(), all.size(), sum, 20, &made);
            said = "HTTP/1.1 101 Yes\r\nSec-WebSocket-Accept: " + base64(sum, 20) + "\r\n\r\n";
        }
        for (int count = dice() % 200; count > 0; count--) said += char(round % 2 ? dice() : "\x82\x05\0\0\0\x01{}"[dice() % 8]);
        cable.in.assign(said.begin(), said.end());
        link.step(now += 10);
        gotOn += link.status == Status::on;
    }
    sure(gotOn == 0, "4,000 calls full of rubbish: none gets in, nothing falls over");
    Framer framer;
    uint8_t huge[] = { 0xFF, 0xFF, 0xFF, 0xFF };
    sure(!framer.add(huge, 4), "A message of four gigabytes is refused at its first four bytes");
    return failed ? 1 : 0;
}
