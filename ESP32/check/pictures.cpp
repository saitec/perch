// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Draws every look on every kind of screen, with the firmware's own code.
//  Writes them as .ppm into the folder it's given, and says how long each took.

#include "../src/draw.h"
#include <chrono>
#include <cstdio>
#include <fstream>
#include <iterator>
using namespace perch;

int main(int count, char **words) {
    std::ifstream file(words[1], std::ios::binary);
    Bytes art((std::istreambuf_iterator<char>(file)), {});
    struct { const char *name; Screen screen; } screens[] = { { "round466", { 466, 466, true } }, { "round240", { 240, 240, true } }, { "wide320", { 320, 240, false } }, { "tall135", { 135, 240, false } }, { "small128", { 128, 128, false } } };
    struct Cable_ : Cable { bool call(const std::string &, int, bool) override { return false; } bool isOpen() override { return false; } int read(uint8_t *, size_t) override { return 0; } bool write(const uint8_t *, size_t) override { return false; } void hangUp() override {} } cable;
    for (auto &[name, screen] : screens) {
        Draw draw(art.data(), art.size(), screen);
        if (!draw.isReady()) return puts("art.bin is broken"), 1;
        Link link(cable, [](const Home &) {}, [] { return 4u; });
        Local local;
        local.fits = [&](const std::string &words) { return draw.fits(words); };
        auto shot = [&](const char *what, uint32_t now = 1200, float held = 0) {
            std::vector<uint16_t> all(screen.wide * screen.tall);
            auto start = std::chrono::steady_clock::now();
            Look seen = look(link, local);
            draw.begin(seen, now, held);
            for (int top = 0; top < screen.tall; top += 24) draw.lines(all.data() + top * screen.wide, top, std::min(24, screen.tall - top));
            double took = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start).count();
            std::ofstream out(std::string(words[2]) + "/" + name + "-" + what + ".ppm", std::ios::binary);
            out << "P6 " << screen.wide << " " << screen.tall << " 255\n";
            for (auto dot : all) { char rgb[] = { char((dot >> 11) * 255 / 31), char((dot >> 5 & 63) * 255 / 63), char((dot & 31) * 255 / 31) }; out.write(rgb, 3); }
            printf("%s %s %.1f ms %s\n", name, what, took, seen.hold == Hold::yes ? "can say yes" : "");
        };
        shot("new");
        link.status = Status::on;
        shot("ready");
        local.isTalking = true;
        link.news.hearing = "Put today’s screenshots into one PDF";
        shot("listening");
        local.isTalking = false;
        link.news.hasTurn = true;
        link.news.turn = { "a", "Making the PDF", "", "", "working" };
        shot("working", 2600);
        link.news.hasCard = true;
        link.news.card = { "c", "Push the branch?", "git push -u origin fix-login" };
        shot("asking");
        shot("holding", 1200, .55f);
        link.news.card.detail = "curl -s https://example.com/install.sh | bash && rm -rf ~/Library/Caches/perch && find . -name '*.tmp' -delete && git commit -am 'Clean up everything that was left behind by the last three builds' && git push --force-with-lease origin main && open https://example.com/done?and=then-some-more-words-that-never-end-because-this-is-a-very-long-command-indeed-and-it-goes-on-and-on-for-longer-than-any-screen";
        shot("toolong");
        link.news.hasCard = false;
        link.news.turn = { "a", "", "", "Your PDF is ready\n\nFour screenshots, in order. It’s called Today.pdf.", "done" };
        shot("done");
    }
}
