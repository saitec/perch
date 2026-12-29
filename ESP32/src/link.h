// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Stays connected to one Mac: a WebSocket to the meeting place, and the sealed
//  line through it. It never blocks for long and knows nothing of Wi-Fi: whoever
//  owns it gives it a cable, so the same code runs on the chip and in the checks.

#pragma once
#include "line.h"
#include <functional>
#include <memory>
#include <random>

namespace perch {
/// Anything bytes go through.
struct Cable {
    virtual ~Cable() {}
    virtual bool call(const std::string &host, int port, bool isSecret) = 0;
    virtual bool isOpen() = 0;
    virtual int read(uint8_t *to, size_t most) = 0;
    virtual bool write(const uint8_t *data, size_t count) = 0;
    virtual void hangUp() = 0;
};

struct Turn { std::string id, step, say, more, state; };
struct Card { std::string id, title, detail; };
/// What the Mac tells a small device. It sends no more than this (Phones.brief).
struct News { std::string name; bool hasTurn = false, hasCard = false; Turn turn; Card card; std::string hearing; };

enum class Status { none, looking, on, away, refused };

class Link {
public:
    Link(Cable &cable, std::function<void(const Home &)> keep, std::function<uint32_t()> chance) : cable(cable), keep(keep), chance(chance) {}
    Home home;
    News news;
    Status status = Status::none;
    /// Goes up with everything new.
    uint32_t changes = 0;
    std::string name = "ESP32";

    void pair(const Home &to);
    void forget();
    /// One small step. Call it all the time, with the time in milliseconds.
    void step(uint32_t now);
    /// The only four things a device can say. A Mac hangs up on anything else.
    bool reply(const std::string &card, bool isYes);
    bool stop(const std::string &turn);
    bool listen(bool on);
private:
    enum class Stage { idle, upgrading, shaking, open };
    Cable &cable;
    std::function<void(const Home &)> keep;
    std::function<uint32_t()> chance;
    Stage stage = Stage::idle;
    std::unique_ptr<Line> line;
    Framer framer;
    std::string head, accept;
    Bytes raw, message;
    uint32_t next = 0, wait = 1000, since = 0, beat = 0, heard = 0;
    int refusals = 0, code = 0;
    bool usedOld = false;

    void become(Status to) { if (status != to) { status = to; changes++; } }
    void call(uint32_t now);
    void end(uint32_t now);
    bool upgrade();
    bool frames();
    bool send(int kind, const uint8_t *data, size_t count);
    bool say(const std::string &json);
    bool take(const Bytes &one);
    bool hear(const std::string &json);
};
/// Where a site is: host and port.
bool address(const std::string &site, std::string &host, int &port, bool &isSecret);
}
