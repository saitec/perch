// SPDX-License-Identifier: GPL-3.0-or-later

#include "board.h"
#include <Arduino.h>
#include <M5Unified.h>
#include <lgfx/v1/panel/Panel_GC9A01.hpp>
#include <lgfx/v1/touch/Touch_CSTxxx.hpp>
#if CONFIG_IDF_TARGET_ESP32S3
#include <lgfx/v1/panel/Panel_CO5300.hpp>
#endif

namespace perch::board {
static lgfx::LGFX_Device *glass = nullptr;
static std::string called;
static bool isM5 = false, isRound = false;
static int button = -1, buttonOn = LOW;
static lgfx::ITouch *touch = nullptr;

#if CONFIG_IDF_TARGET_ESP32S3
/// GC9A01 on SPI, 240 dots across. The pins are Elecrow's, as figOS found them.
struct CrowPanel : lgfx::LGFX_Device {
    lgfx::Bus_SPI bus;
    lgfx::Panel_GC9A01 face;
    lgfx::Light_PWM lamp;
    lgfx::Touch_CST816S finger;
    CrowPanel() {
        // The screen has a switch of its own.
        pinMode(1, OUTPUT); digitalWrite(1, HIGH);
        pinMode(40, OUTPUT); digitalWrite(40, HIGH);
        delay(20);
        { auto c = bus.config(); (c.spi_host = SPI2_HOST, c.freq_write = 80000000, c.pin_sclk = 10, c.pin_mosi = 11, c.pin_miso = -1, c.pin_dc = 3); bus.config(c); face.setBus(&bus); }
        { auto c = face.config(); (c.pin_cs = 9, c.pin_rst = 14, c.pin_busy = -1, c.invert = true, c.rgb_order = false, c.readable = false, c.bus_shared = false); face.config(c); }
        { auto c = lamp.config(); (c.pin_bl = 46, c.freq = 20000, c.pwm_channel = 7); lamp.config(c); face.setLight(&lamp); }
        { auto c = finger.config(); (c.i2c_port = 0, c.i2c_addr = 0x15, c.pin_sda = 6, c.pin_scl = 7, c.pin_int = 5, c.pin_rst = 13, c.freq = 400000, c.x_max = 239, c.y_max = 239); finger.config(c); face.setTouch(&finger); }
        setPanel(&face);
        (board::button = 41, board::touch = &finger);
    }
};
/// CO5300 on four wires, 466 dots across. Two editions, which differ in where the resets are.
struct Waveshare : lgfx::LGFX_Device {
    struct Panel : lgfx::Panel_CO5300 {
        Panel() { (_cfg.memory_width = _cfg.memory_height = 480, _cfg.panel_width = _cfg.panel_height = 466, _cfg.offset_x = 6); }
        const uint8_t *getInitCommands(uint8_t part) const override {
            static constexpr uint8_t all[] = { 0xFE, 1, 0x20, 0x19, 1, 0x10, 0x1C, 1, 0xA0, 0xFE, 1, 0x00, 0xC4, 1, 0x80, 0x3A, 1, 0x55, 0x35, 1, 0x00, 0x53, 1, 0x20, 0x51, 1, 0x00, 0x63, 1, 0xFF, 0x11, 0 + CMD_INIT_DELAY, 200, 0x29, 0 + CMD_INIT_DELAY, 50, 0xFF, 0xFF };
            return part ? nullptr : all;
        }
    };
    lgfx::Bus_SPI bus;
    Panel face;
    lgfx::Touch_CST9217 finger;
    explicit Waveshare(bool isC) {
        { auto c = bus.config(); (c.spi_host = SPI2_HOST, c.freq_write = 40000000, c.pin_sclk = 38, c.pin_io0 = 4, c.pin_io1 = 5, c.pin_io2 = 6, c.pin_io3 = 7, c.pin_dc = -1, c.spi_3wire = true); bus.config(c); face.setBus(&bus); }
        { auto c = face.config(); (c.pin_cs = 12, c.pin_rst = isC ? 1 : 39, c.pin_busy = -1, c.readable = false, c.bus_shared = false); face.config(c); }
        { auto c = finger.config(); (c.i2c_port = 0, c.i2c_addr = 0x5A, c.pin_sda = 15, c.pin_scl = 14, c.pin_int = 11, c.pin_rst = isC ? 2 : 40, c.freq = 400000, c.x_max = 465, c.y_max = 465); finger.config(c); face.setTouch(&finger); }
        setPanel(&face);
        (board::button = 0, board::touch = &finger);
    }
};
#endif

/// The button every plain board has: the one that also starts an installation.
static constexpr int BOOT_BUTTON =
#if CONFIG_IDF_TARGET_ESP32 || CONFIG_IDF_TARGET_ESP32S3 || CONFIG_IDF_TARGET_ESP32S2
    0;
#else
    9;
#endif
#if CONFIG_IDF_TARGET_ESP32S3
static constexpr int LAMP = 48;
#elif CONFIG_IDF_TARGET_ESP32
static constexpr int LAMP = 2;
#else
static constexpr int LAMP = 8;
#endif

void begin(const std::string &name) {
#if CONFIG_IDF_TARGET_ESP32S3
    if (name == "crowpanel") (glass = new CrowPanel, called = "CrowPanel 1.28");
    if (name == "waveshare" || name == "waveshare-c") (glass = new Waveshare(name == "waveshare-c"), called = "Waveshare 1.75");
    if (glass) { glass->init(); isRound = true; }
#endif
#ifndef PERCH_EMULATOR
    if (!glass) {
        auto how = M5.config();
        (how.serial_baudrate = 0, how.internal_mic = false, how.internal_spk = false, how.internal_imu = false, how.internal_rtc = false);
        M5.begin(how);
        isM5 = M5.getBoard() != m5::board_t::board_unknown;
        if (isM5) called = "M5Stack";
        if (isM5 && M5.Display.width() >= 100 && M5.Display.height() >= 100 && !M5.Display.isEPD()) {
            glass = &M5.Display;
            switch (M5.getBoard()) {
            case m5::board_t::board_M5Dial: isRound = true; break;
            case m5::board_t::board_M5StopWatch: isRound = true; break;
            default: break;
            }
        }
    }
#endif
    if (glass) { glass->setColorDepth(16); glass->fillScreen(0); }
    if (!isM5 && button < 0) button = BOOT_BUTTON;
    if (button >= 0) pinMode(button, INPUT_PULLUP);
    if (called.empty()) called = "ESP32";
}
Screen screen() {
#ifdef PERCH_EMULATOR
    // A round one that goes nowhere, so the emulator draws every picture too.
    return { 240, 240, true };
#endif
    return glass ? Screen{ glass->width(), glass->height(), isRound } : Screen{};
}
std::string name() { return called; }
bool isDown() {
    if (button >= 0 && digitalRead(button) == buttonOn) return true;
    // Asking the glass takes a moment, so not more than a hundred times a second.
    static uint32_t asked = 0;
    static bool was = false;
    if (millis() - asked < 10) return was;
    asked = millis();
#ifndef PERCH_EMULATOR
    if (isM5) { M5.update(); return was = M5.BtnA.isPressed() || M5.BtnB.isPressed() || M5.BtnC.isPressed() || M5.BtnEXT.isPressed() || M5.Touch.getCount() > 0; }
#endif
    lgfx::touch_point_t point;
    return was = touch && glass->getTouchRaw(&point, 1) > 0;
}
void push(int top, int count, uint16_t *dots) { if (glass) glass->pushImage(0, top, glass->width(), count, reinterpret_cast<lgfx::swap565_t *>(dots)); }
void light(int much) { if (glass) glass->setBrightness(much); }
void lamp(const Look &look, uint32_t now) {
    static uint32_t last = 0;
    if (glass || isM5 || now - last < 40) return;
    last = now;
    // Breathing while there's something going on.
    int soft = 6 + 18 * (1 + sin(now / 400.0)) / 2, r = 0, g = 0, b = 0;
    switch (look.mood) {
    case Mood::away: r = 3; break;
    case Mood::idle: b = 3; break;
    case Mood::hearing: r = g = b = 24; break;
    case Mood::working: (g = soft / 2, b = soft); break;
    case Mood::asking: (r = soft, g = soft / 3); break;
    case Mood::done: g = 14; break;
    case Mood::failed: r = 16; break;
    }
#if CONFIG_IDF_TARGET_ESP32
    analogWrite(LAMP, max(r, max(g, b)) * 4);
#else
    rgbLedWrite(LAMP, r, g, b);
#endif
}
}
