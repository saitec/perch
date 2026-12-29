// SPDX-License-Identifier: GPL-3.0-or-later
//
//  What's in your hand: its screen, and whether you're holding it. M5Stack's
//  devices are found by M5Unified. Two round ones are named when you set them up.
//  Everything else has at least a button and maybe a light.

#pragma once
#include "draw.h"

namespace perch::board {
/// The names the setup page knows. "" looks for itself.
void begin(const std::string &name);
Screen screen();
std::string name();
/// Any finger on the glass, or any button but the one that turns it off.
bool isDown();
void push(int top, int count, uint16_t *dots);
/// 0 to 255.
void light(int much);
/// For the ones without a screen.
void lamp(const Look &look, uint32_t now);
}
