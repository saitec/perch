// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The firmware's own line and looks, running here instead of on a chip.
//  check.mjs tells it what to do, one line of JSON each, and reads what it says.

#include "../src/look.h"
#include <ArduinoJson.h>
#include <arpa/inet.h>
#include <chrono>
#include <cstdio>
#include <iostream>
#include <netdb.h>
#include <netinet/in.h>
#include <poll.h>
#include <sys/socket.h>
#include <unistd.h>
using namespace perch;

struct Socket : Cable {
    int line = -1;
    bool isCut = false;
    bool call(const std::string &host, int port, bool isSecret) override {
        if (isSecret || isCut) return false;
        sockaddr_in to{};
        (to.sin_family = AF_INET, to.sin_port = htons(port));
        inet_pton(AF_INET, host.c_str(), &to.sin_addr);
        line = socket(AF_INET, SOCK_STREAM, 0);
        if (connect(line, (sockaddr *)&to, sizeof to) == 0) return true;
        hangUp();
        return false;
    }
    bool isOpen() override { return line >= 0 && !isCut; }
    int read(uint8_t *to, size_t most) override {
        if (line < 0) return -1;
        ssize_t count = recv(line, to, most, MSG_DONTWAIT);
        return count > 0 ? int(count) : count == 0 ? -1 : errno == EAGAIN || errno == EWOULDBLOCK ? 0 : -1;
    }
    bool write(const uint8_t *data, size_t count) override { return line >= 0 && ::send(line, data, count, MSG_NOSIGNAL) == ssize_t(count); }
    void hangUp() override { if (line >= 0) close(line); line = -1; }
};

int main() {
    Socket cable;
    std::random_device dice;
    Link link(cable, [](const Home &home) { printf("{\"kept\":\"%s\",\"old\":%d}\n", base64(home.key.data(), home.key.size()).c_str(), !home.old.empty()); fflush(stdout); }, [&] { return uint32_t(dice()); });
    Local local;
    local.fits = [](const std::string &words) { return words.size() < 200; };
    Finger finger;
    bool isDown = false;
    uint32_t seen = 0, start = uint32_t(std::chrono::steady_clock::now().time_since_epoch().count() / 1000000);
    std::string last, typed;
    for (;;) {
        uint32_t now = uint32_t(std::chrono::steady_clock::now().time_since_epoch().count() / 1000000) - start;
        pollfd in{ 0, POLLIN, 0 };
        if (poll(&in, 1, 2) > 0) {
            char some[4096];
            ssize_t count = read(0, some, sizeof some);
            if (count <= 0) return 0;
            typed.append(some, count);
        }
        for (size_t end; (end = typed.find('\n')) != std::string::npos; typed.erase(0, end + 1)) {
            JsonDocument all;
            deserializeJson(all, typed.substr(0, end));
            if (all["pair"].is<JsonObject>()) { Home home; (home.site = all["pair"]["s"] | "", home.room = all["pair"]["r"] | "", home.device = all["pair"]["d"] | "", home.key = unbase64(all["pair"]["k"] | "")); link.pair(home); }
            if (all["down"].is<bool>()) isDown = all["down"];
            if (all["cut"].is<bool>()) cable.isCut = all["cut"];
        }
        link.step(now);
        Look what = look(link, local);
        auto does = finger.step(isDown, now, what);
        using Does = Finger::Does;
        if (does == Does::talk) local.isTalking = link.listen(true);
        if (does == Does::heard) { local.isTalking = false; link.listen(false); }
        if (does == Does::yes || does == Does::no) link.reply(finger.about, does == Does::yes);
        if (does == Does::stop) link.stop(finger.about);
        if (does == Does::dismiss) local.dismissed = finger.about;
        if (link.status != Status::on) local.isTalking = false;
        (void)seen;
        JsonDocument out;
        (out["say"] = what.say, out["whole"] = what.whole, out["mood"] = int(what.mood), out["canYes"] = what.hold == Hold::yes);
        std::string line;
        serializeJson(out, line);
        if (line != last) { puts((last = line).c_str()); fflush(stdout); }
    }
}
