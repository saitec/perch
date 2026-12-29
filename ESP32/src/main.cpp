// SPDX-License-Identifier: GPL-3.0-or-later
//
//  Perch in your hand: hold it and talk to your Mac. This file puts the parts
//  together and answers the setup page on the cable.

#include "board.h"
#include <Arduino.h>
#include <ArduinoJson.h>
#include <NetworkClientSecure.h>
#include <Preferences.h>
#include <WiFi.h>

using namespace perch;
extern const uint8_t art[] asm("_binary_src_art_bin_start"), artEnd[] asm("_binary_src_art_bin_end");
SET_LOOP_TASK_STACK_SIZE(16 * 1024);

// MARK: The way out

#ifdef PERCH_EMULATOR
/// The emulator has no Wi-Fi. One byte says what comes: 1 call, 2 bytes, 3 hang up.
struct Wire : Cable {
    bool on = false;
    Bytes in;
    bool call(const std::string &, int, bool) override { hangUp(); Serial1.write(1); in.clear(); on = true; return true; }
    bool isOpen() override { return on; }
    int read(uint8_t *to, size_t most) override {
        while (Serial1.available() >= 3 || !left) {
            if (!left) { if (Serial1.available() < 3) break; kind = Serial1.read(); left = Serial1.read() << 8; left |= Serial1.read(); if (kind == 3) { left = 0; on = false; return in.empty() ? -1 : 0; } if (!left) break; }
            uint8_t some[256];
            int count = Serial1.read(some, std::min<int>(left, sizeof some));
            if (count <= 0) break;
            in.insert(in.end(), some, some + count);
            left -= count;
        }
        size_t count = std::min(most, in.size());
        std::copy_n(in.begin(), count, to);
        in.erase(in.begin(), in.begin() + count);
        return count;
    }
    bool write(const uint8_t *data, size_t count) override { uint8_t head[] = { 2, uint8_t(count >> 8), uint8_t(count) }; Serial1.write(head, 3); return on && Serial1.write(data, count) == count; }
    void hangUp() override { if (on) Serial1.write(3); on = false; }
private:
    int left = 0, kind = 0;
};
#else
struct Wire : Cable {
    NetworkClientSecure secret;
    NetworkClient plain;
    NetworkClient *line = nullptr;
    bool call(const std::string &host, int port, bool isSecret) override {
        hangUp();
        if (WiFi.status() != WL_CONNECTED) return false;
        // Checked against the same list of names a browser trusts.
        if (isSecret) { secret.useBuiltinCACertBundle(); secret.setHandshakeTimeout(10); }
        line = isSecret ? &secret : &plain;
        if (!line->connect(host.c_str(), port, 6000)) { hangUp(); return false; }
        line->setNoDelay(true);
        return true;
    }
    bool isOpen() override { return line && line->connected(); }
    int read(uint8_t *to, size_t most) override {
        if (!line) return -1;
        int count = line->available();
        if (count <= 0) return line->connected() ? 0 : -1;
        count = line->read(to, std::min<size_t>(most, count));
        return count < 0 ? 0 : count;
    }
    bool write(const uint8_t *data, size_t count) override { return line && line->write(data, count) == count; }
    void hangUp() override { if (line) line->stop(); line = nullptr; }
};
#endif

// MARK: What stays when it's off

static Preferences drawer;
static std::string stored(const char *name) { return drawer.isKey(name) ? drawer.getString(name).c_str() : ""; }
static void store(const char *name, const std::string &words) { if (words.empty()) drawer.remove(name); else if (stored(name) != words) drawer.putString(name, words.c_str()); }
/// In one piece, so power that goes in the middle never leaves half a key.
static void keep(const Home &home) {
    if (!home.isReal()) return store("home", "");
    JsonDocument all;
    (all["s"] = home.site, all["r"] = home.room, all["d"] = home.device, all["m"] = home.name, all["k"] = base64(home.key.data(), home.key.size()));
    if (!home.old.empty()) all["o"] = base64(home.old.data(), home.old.size());
    std::string words;
    serializeJson(all, words);
    store("home", words);
}
static Home home(JsonVariantConst all) {
    Home out;
    (out.site = all["s"] | "", out.room = all["r"] | "", out.device = all["d"] | "", out.name = all["m"] | "Mac", out.key = unbase64(all["k"] | ""), out.old = unbase64(all["o"] | ""));
    return out;
}

static Wire wire;
static Link line(wire, keep, [] { return esp_random(); });
static Draw *pen = nullptr;
static Local here;
static Finger finger;
/// What's on the glass right now, whole. A finger always means this, never what's still being drawn.
static Look shown;
static uint32_t drawn = 0;
#ifdef PERCH_EMULATOR
static bool isPressed = false, hasJoined = false;
#endif

// MARK: The cable

static bool hasNet() {
#ifdef PERCH_EMULATOR
    return hasJoined;
#else
    return WiFi.status() == WL_CONNECTED;
#endif
}
static const char *word(Status status) { static const char *all[] = { "none", "looking", "on", "away", "refused" }; return all[int(status)]; }
static void say(Print &to, const JsonDocument &all) { std::string words; serializeJson(all, words); to.print("\nperch "); to.println(words.c_str()); }
/// The setup page's questions. None of the answers ever has a key or a password in it.
static void answer(Print &to, const std::string &words) {
    JsonDocument all, out;
    if (deserializeJson(all, words)) return;
    std::string what = all["what"] | "";
    if (what == "who") {
        auto who = out["who"].to<JsonObject>();
        (who["version"] = PERCH_VERSION, who["chip"] = CONFIG_IDF_TARGET, who["board"] = board::name(), who["is"] = stored("board"), who["wide"] = here.hasScreen ? board::screen().wide : 0);
        (who["wifi"] = hasNet(), who["network"] = stored("wifi"), who["mac"] = word(line.status), who["free"] = ESP.getFreeHeap(), who["least"] = ESP.getMinFreeHeap(), who["drawn"] = drawn, who["stack"] = uxTaskGetStackHighWaterMark(nullptr));
        say(to, out);
    } else if (what == "networks") {
        auto list = out["networks"].to<JsonArray>();
#ifndef PERCH_EMULATOR
        WiFi.mode(WIFI_STA);
        int count = WiFi.scanNetworks();
        for (int at = 0; at < count && list.size() < 20; at++) {
            std::string name = WiFi.SSID(at).c_str();
            bool isNew = !name.empty();
            for (JsonVariant one : list) if (one["name"] == name) isNew = false;
            if (!isNew) continue;
            auto one = list.add<JsonObject>();
            (one["name"] = name, one["strength"] = WiFi.RSSI(at), one["locked"] = WiFi.encryptionType(at) != WIFI_AUTH_OPEN);
        }
        WiFi.scanDelete();
#else
        auto one = list.add<JsonObject>();
        (one["name"] = "Home", one["strength"] = -50, one["locked"] = true);
#endif
        say(to, out);
    } else if (what == "join") {
        std::string name = all["name"] | "", password = all["password"] | "";
        bool went = true;
#ifndef PERCH_EMULATOR
        WiFi.mode(WIFI_STA);
        WiFi.disconnect();
        WiFi.begin(name.c_str(), password.empty() ? nullptr : password.c_str());
        went = WiFi.waitForConnectResult(15000) == WL_CONNECTED;
#else
        went = hasJoined = password != "wrong";
#endif
        // Only one that works is worth remembering.
        if (went) (store("wifi", name), store("password", password));
        out["joined"] = went;
        say(to, out);
    } else if (what == "board") {
        store("board", all["is"] | "");
        out["board"] = true;
        say(to, out);
        to.flush();
        delay(200);
        ESP.restart();
    } else if (what == "pair") {
        Home to_ = home(all["home"]);
        to_.old.clear();
        out["paired"] = to_.isReal();
        if (to_.isReal()) line.pair(to_);
        say(to, out);
#ifdef PERCH_EMULATOR
    } else if (what == "finger") {
        isPressed = all["down"];
    } else if (what == "look") {
        (out["look"]["say"] = shown.say, out["look"]["whole"] = shown.whole);
        say(to, out);
#endif
    } else if (what == "forget") {
        for (auto one : { "home", "wifi", "password", "board" }) store(one, "");
        out["forgot"] = true;
        say(to, out);
        to.flush();
        delay(200);
        ESP.restart();
    }
}
/// Both ways a cable can reach the chip. Anything that isn't ours is left alone.
template <class Port> static void listen(Port &port, std::string &typed) {
    for (int most = 512; most > 0 && port.available(); most--) {
        char one = port.read();
        if (one != '\n' && one != '\r') { if (typed.size() < 1500) typed += one; continue; }
        if (typed.rfind("perch ", 0) == 0) answer(port, typed.substr(6));
        typed.clear();
    }
}

// MARK: Going round

/// Draws one strip each time round, so a finger and the network never wait for a picture.
static void paint(const Look &wanted, uint32_t now) {
    static constexpr int TALL = 24;
    static uint16_t *strip = nullptr;
    static int top = -1, bottom = 0;
    static uint32_t since = 0;
    static float lastHeld = -1;
    static Look next;
    static std::string words;
    const Screen screen = pen->screen;
    if (!strip) strip = (uint16_t *)heap_caps_malloc(screen.wide * TALL * 2, MALLOC_CAP_DMA | MALLOC_CAP_INTERNAL);
    if (!strip) return;
    if (top < 0) {
        float held = finger.full(now);
        std::string fresh = std::to_string(int(wanted.mood)) + wanted.say + "\n" + wanted.whole + "\n" + wanted.hint + "\n" + wanted.about;
        bool isNew = fresh != words, isLive = held != lastHeld || wanted.mood == Mood::hearing || wanted.mood == Mood::working || wanted.mood == Mood::asking;
        if (!isNew && now - since < (isLive ? 25 : wanted.mood == Mood::idle ? 60 : 1000)) return;
        (next = wanted, words = fresh, lastHeld = held, since = now);
        pen->begin(next, now, held);
        // Only the petals move while it waits.
        auto part = pen->moving();
        bool isAll = isNew || isLive;
        (top = isAll ? 0 : part.first & ~1, bottom = isAll ? screen.tall : (part.second + 1) & ~1);
    }
    int count = std::min(TALL, bottom - top);
    pen->lines(strip, top, count, true);
    board::push(top, count, strip);
    top += count;
    if (top >= bottom) { top = -1; shown = next; drawn++; }
}
/// Bright when something happens, dark when nothing has for a while.
static void light(bool isDown, uint32_t now) {
    static uint32_t last = 0, changes = 0;
    static int is = -1;
    if (isDown || changes != line.changes || here.isTalking) (last = now, changes = line.changes);
    int much = now - last < 60000 ? 200 : now - last < 300000 ? 40 : 0;
    if (much != is) board::light(is = much);
}

void setup() {
    Serial.setRxBufferSize(2048);
    Serial.begin(115200);
#if ARDUINO_USB_CDC_ON_BOOT
    // Never waits for somebody to read it.
    Serial.setTxTimeoutMs(5);
    Serial0.setRxBufferSize(2048);
    Serial0.begin(115200);
#endif
#ifdef PERCH_EMULATOR
    Serial1.setRxBufferSize(16384);
    Serial1.begin(921600, SERIAL_8N1, 16, 17);
#endif
    drawer.begin("perch");
    board::begin(stored("board"));
    Screen screen = board::screen();
    here.hasScreen = screen.wide > 0;
    if (here.hasScreen) pen = new Draw(art, artEnd - art, screen);
    here.fits = [](const std::string &words) { return pen && pen->fits(words); };
    line.name = board::name();
#ifndef PERCH_EMULATOR
    if (auto name = stored("wifi"); !name.empty()) { WiFi.mode(WIFI_STA); WiFi.setAutoReconnect(true); WiFi.begin(name.c_str(), stored("password").empty() ? nullptr : stored("password").c_str()); }
#else
    hasJoined = !stored("wifi").empty();
#endif
    JsonDocument all;
    if (auto words = stored("home"); !words.empty() && !deserializeJson(all, words)) { line.home = home(all); if (line.home.isReal()) line.status = Status::looking; }
    // Ready. The setup page waits for this.
    answer(Serial, "{\"what\":\"who\"}");
#if ARDUINO_USB_CDC_ON_BOOT
    answer(Serial0, "{\"what\":\"who\"}");
#endif
}

void loop() {
    static std::string typed, typed0;
    listen(Serial, typed);
#if ARDUINO_USB_CDC_ON_BOOT
    listen(Serial0, typed0);
#endif
    uint32_t now = millis();
    here.hasWifi = hasNet();
    if (here.hasWifi) line.step(now);
    if (line.status != Status::on) here.isTalking = false;
    Look wanted = look(line, here);
    if (!pen) shown = wanted;
#ifdef PERCH_EMULATOR
    bool isDown = isPressed;
#else
    bool isDown = board::isDown();
#endif
    using Does = Finger::Does;
    switch (finger.step(isDown, now, shown)) {
    case Does::talk: here.isTalking = line.listen(true); break;
    case Does::heard: if (here.isTalking) { here.isTalking = false; line.listen(false); } break;
    case Does::yes: line.reply(finger.about, true); break;
    case Does::no: line.reply(finger.about, false); break;
    case Does::stop: line.stop(finger.about); break;
    case Does::dismiss: here.dismissed = finger.about; break;
    case Does::nothing: break;
    }
    if (pen) { paint(wanted, now); light(isDown, now); } else board::lamp(wanted, now);
    delay(1);
}
