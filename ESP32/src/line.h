// SPDX-License-Identifier: GPL-3.0-or-later
//
//  The device's end of the private line: the same steps as Sealed.swift and
//  Web/public/line.js. Fresh X25519 keys proven with the shared key, HKDF for one
//  key each way, AES-GCM and a number that only goes up. The maths is the chip
//  maker's own (PSA crypto), so nothing here is home-made but the order.

#pragma once
#include <cstdint>
#include <string>
#include <vector>

namespace perch {
using Bytes = std::vector<uint8_t>;

std::string base64(const uint8_t *data, size_t count);
/// Empty when it isn't base64. Takes both alphabets, with or without the = at the end.
Bytes unbase64(const std::string &words);

/// What a Mac's link told us. `old` is the key before, until the Mac has used the new one.
struct Home {
    std::string site, room, device, name = "Mac";
    Bytes key, old;
    bool isReal() const;
};

/// Cuts a stream back into messages. Each starts with its length in four bytes.
class Framer {
public:
    static constexpr size_t MOST = 24 << 10;
    static Bytes frame(const Bytes &data);
    /// False when somebody says something too big is coming.
    bool add(const uint8_t *data, size_t count);
    bool next(Bytes &out);
private:
    Bytes rest;
};

class Line {
public:
    ~Line();
    /// What to say first. Empty when the chip can't make a key.
    std::string hello(const Home &home, const Bytes &key);
    /// The Mac's answer. False unless it knows the same key and nobody swapped one on the way.
    bool finish(const std::string &answer);
    bool seal(const Bytes &clear, Bytes &out);
    bool open(const Bytes &sealed, Bytes &out);
private:
    Bytes shared, mine, theirs;
    std::string device;
    uint32_t secret = 0, out = 0, back = 0;
    uint64_t sent = 0, received = 0;
};
}
