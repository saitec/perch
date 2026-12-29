// SPDX-License-Identifier: GPL-3.0-or-later

#include "link.h"
#include <ArduinoJson.h>
#include <algorithm>
#include <cstdlib>
#include <cstring>
#include <psa/crypto.h>

namespace perch {
bool address(const std::string &site, std::string &host, int &port, bool &isSecret) {
    isSecret = site.rfind("https://", 0) == 0;
    if (!isSecret && site.rfind("http://", 0) != 0) return false;
    host = site.substr(isSecret ? 8 : 7);
    host = host.substr(0, host.find('/'));
    port = isSecret ? 443 : 80;
    auto colon = host.find(':');
    if (colon != std::string::npos) { port = atoi(host.c_str() + colon + 1); host.resize(colon); }
    for (char one : host) if (!isalnum((unsigned char)one) && one != '.' && one != '-') return false;
    return !host.empty() && port > 0 && port < 65536;
}

void Link::pair(const Home &to) { end(0); home = to; keep(home); (refusals = 0, wait = 1000, next = 0, news = News()); become(home.isReal() ? Status::looking : Status::none); }
void Link::forget() { pair(Home()); }

void Link::call(uint32_t now) {
    std::string host;
    int port;
    bool isSecret;
    if (!address(home.site, host, port, isSecret)) return become(Status::none);
    (head.clear(), raw.clear(), message.clear(), code = 0, framer = Framer(), line = nullptr);
    if (!cable.call(host, port, isSecret)) return end(now);
    uint8_t dice[16];
    for (auto &one : dice) one = chance();
    std::string key = base64(dice, 16), all = key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
    uint8_t sum[20];
    size_t made = 0;
    psa_crypto_init();
    accept = psa_hash_compute(PSA_ALG_SHA_1, (const uint8_t *)all.data(), all.size(), sum, 20, &made) == PSA_SUCCESS ? base64(sum, 20) : "";
    std::string ask = "GET /room/" + home.room + " HTTP/1.1\r\nHost: " + host + (port == 443 || port == 80 ? "" : ":" + std::to_string(port)) + "\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Version: 13\r\nUser-Agent: Perch\r\nSec-WebSocket-Key: " + key + "\r\n\r\n";
    if (!cable.write((const uint8_t *)ask.data(), ask.size())) return end(now);
    (stage = Stage::upgrading, since = beat = heard = now);
}
/// Everything that ends a call comes through here, and says when to try again.
void Link::end(uint32_t now) {
    // Somebody answered the door and said no, every time: this device was removed on the Mac.
    if (stage == Stage::shaking && code == 1000) refusals++;
    bool was = stage == Stage::open;
    cable.hangUp();
    (stage = Stage::idle, line = nullptr);
    if (status == Status::none) return;
    become(refusals >= 6 ? Status::refused : code == 4404 || (status == Status::away && !was) ? Status::away : Status::looking);
    next = now + (was ? 300 : wait);
    wait = was ? 1000 : std::min<uint32_t>(wait * 8 / 5, status == Status::refused ? 60000 : 8000);
}

void Link::step(uint32_t now) {
    if (!home.isReal()) return;
    if (stage == Stage::idle) { if (int32_t(now - next) >= 0) call(now); return; }
    uint8_t some[1024];
    // A while at a time, so a finger is never kept waiting.
    for (int turn = 0; turn < 8; turn++) {
        int count = cable.read(some, sizeof some);
        if (count < 0) return end(now);
        if (count == 0) break;
        heard = now;
        raw.insert(raw.end(), some, some + count);
        if (raw.size() > Framer::MOST + 2048) return end(now);
        if (stage == Stage::upgrading && !upgrade()) return end(now);
        if (stage != Stage::upgrading && !frames()) return end(now);
    }
    if (!cable.isOpen()) return end(now);
    if (stage != Stage::open && now - since > 12000) return end(now);
    if (now - heard > 70000) return end(now);
    if (now - beat > 25000) { beat = now; if (!send(1, (const uint8_t *)"ping", 4)) return end(now); }
}
bool Link::upgrade() {
    static const char END[] = "\r\n\r\n";
    auto at = std::search(raw.begin(), raw.end(), END, END + 4);
    if (at == raw.end()) return raw.size() < 4096;
    head.assign(raw.begin(), at);
    raw.erase(raw.begin(), at + 4);
    if (head.rfind("HTTP/1.1 101", 0) != 0 || accept.empty() || head.find(accept) == std::string::npos) return false;
    line = std::make_unique<Line>();
    // Until the Mac has used the new key, the old one gets a turn too.
    usedOld = !home.old.empty() && refusals % 2;
    std::string hello = line->hello(home, usedOld ? home.old : home.key);
    stage = Stage::shaking;
    if (hello.empty()) return false;
    Bytes framed = Framer::frame(Bytes(hello.begin(), hello.end()));
    return send(2, framed.data(), framed.size());
}
/// The WebSocket's own envelopes. False ends the call.
bool Link::frames() {
    while (raw.size() >= 2) {
        size_t at = 2, count = raw[1] & 127;
        if (raw[1] & 128) return false;
        if (count == 126) { if (raw.size() < 4) return true; count = raw[2] << 8 | raw[3]; at = 4; } else if (count == 127) return false;
        if (count > Framer::MOST + 64) return false;
        if (raw.size() < at + count) return true;
        int kind = raw[0] & 15;
        bool isLast = raw[0] & 128;
        Bytes body(raw.begin() + at, raw.begin() + at + count);
        raw.erase(raw.begin(), raw.begin() + at + count);
        if (kind == 8) { code = body.size() >= 2 ? body[0] << 8 | body[1] : 1005; return false; }
        if (kind == 9 && !send(10, body.data(), body.size())) return false;
        if (kind == 2) message = body; else if (kind == 0) message.insert(message.end(), body.begin(), body.end()); else continue;
        if (message.size() > Framer::MOST + 64) return false;
        if (!isLast) continue;
        if (!framer.add(message.data(), message.size())) return false;
        message.clear();
        for (Bytes one; framer.next(one);) if (!take(one)) return false;
    }
    return true;
}
bool Link::send(int kind, const uint8_t *data, size_t count) {
    Bytes out = { uint8_t(128 | kind) };
    if (count < 126) out.push_back(128 | count); else { out.push_back(128 | 126); out.push_back(count >> 8); out.push_back(count & 255); }
    uint8_t mask[4];
    for (auto &one : mask) { one = chance(); out.push_back(one); }
    for (size_t at = 0; at < count; at++) out.push_back(data[at] ^ mask[at % 4]);
    return cable.write(out.data(), out.size());
}
bool Link::say(const std::string &json) {
    if (stage != Stage::open) return false;
    Bytes clear(1, 0), sealed;
    clear.insert(clear.end(), json.begin(), json.end());
    if (!line->seal(clear, sealed)) return false;
    Bytes framed = Framer::frame(sealed);
    return send(2, framed.data(), framed.size());
}
static std::string packed(const JsonDocument &all) { std::string out; serializeJson(all, out); return out; }

bool Link::take(const Bytes &one) {
    if (stage == Stage::shaking) {
        if (!line->finish(std::string(one.begin(), one.end()))) return false;
        stage = Stage::open;
        JsonDocument all;
        all["hello"]["name"] = name;
        return say(packed(all));
    }
    Bytes clear;
    // One message that doesn't open ends the line.
    if (!line->open(one, clear) || clear.empty()) return false;
    return clear[0] != 0 || hear(std::string(clear.begin() + 1, clear.end()));
}
bool Link::hear(const std::string &json) {
    JsonDocument all;
    if (deserializeJson(all, json)) return false;
    if (all["welcome"].is<JsonObject>()) {
        Bytes fresh = unbase64(all["welcome"]["key"] | "");
        if (fresh.size() != 32) return false;
        (home.old = usedOld ? home.old : home.key, home.key = fresh);
        // Stored first. Only then may the Mac throw the other one away.
        keep(home);
        return say("{\"kept\":{}}");
    }
    JsonObject state = all["state"]["_0"];
    if (state.isNull()) return true;
    News fresh;
    fresh.name = state["name"] | "Mac";
    fresh.hearing = state["hearing"] | "";
    if (JsonObject turn = state["turns"][0]; !turn.isNull()) {
        fresh.hasTurn = true;
        fresh.turn = { turn["id"] | "", turn["step"] | "", turn["ask"] | "", turn["answer"] | "", turn["state"] | "" };
    }
    if (JsonObject card = state["cards"][0]; !card.isNull()) {
        fresh.hasCard = true;
        fresh.card = { card["id"] | "", card["title"] | "", card["detail"] | "" };
    }
    news = fresh;
    if (!home.old.empty() && !usedOld) { home.old.clear(); keep(home); }
    refusals = 0;
    changes++;
    status = Status::on;
    return true;
}

bool Link::reply(const std::string &card, bool isYes) {
    JsonDocument all;
    all["reply"]["card"] = card;
    all["reply"]["_1"] = isYes ? "yes" : "no";
    // Asked and answered: it goes now, not when the Mac has heard.
    if (news.hasCard && news.card.id == card) { news.hasCard = false; changes++; }
    return say(packed(all));
}
bool Link::stop(const std::string &turn) { JsonDocument all; all["stop"]["_0"] = turn; return say(packed(all)); }
bool Link::listen(bool on) { JsonDocument all; all["listen"]["_0"] = on; return say(packed(all)); }
}
