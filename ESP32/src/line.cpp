// SPDX-License-Identifier: GPL-3.0-or-later

#include "line.h"
#include <ArduinoJson.h>
#include <algorithm>
#include <cstring>
#include <psa/crypto.h>

namespace perch {
static const char *LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
static const std::string PHONE = "perch 2 phone", MAC = "perch 2 mac";
static Bytes bytes(const std::string &words) { return Bytes(words.begin(), words.end()); }

std::string base64(const uint8_t *data, size_t count) {
    std::string out;
    for (size_t at = 0; at < count; at += 3) {
        uint32_t three = data[at] << 16 | (at + 1 < count ? data[at + 1] << 8 : 0) | (at + 2 < count ? data[at + 2] : 0);
        out += LETTERS[three >> 18 & 63];
        out += LETTERS[three >> 12 & 63];
        out += at + 1 < count ? LETTERS[three >> 6 & 63] : '=';
        out += at + 2 < count ? LETTERS[three & 63] : '=';
    }
    return out;
}
Bytes unbase64(const std::string &words) {
    Bytes out;
    uint32_t held = 0;
    int bits = 0;
    for (char one : words) {
        if (one == '=') break;
        if (one == '-') one = '+';
        if (one == '_') one = '/';
        const char *found = one ? strchr(LETTERS, one) : nullptr;
        if (!found) return {};
        held = held << 6 | uint32_t(found - LETTERS);
        bits += 6;
        if (bits >= 8) { bits -= 8; out.push_back(held >> bits & 255); }
    }
    return out;
}
bool Home::isReal() const {
    auto isHex = [](const std::string &words) { for (char one : words) if (!strchr("0123456789abcdef", one)) return false; return true; };
    return key.size() == 32 && (old.empty() || old.size() == 32) && room.size() == 64 && isHex(room) && device.size() == 36 && (site.rfind("https://", 0) == 0 || site.rfind("http://", 0) == 0) && site.size() < 200;
}

// MARK: Framing

static void size(Bytes &out, size_t count) { for (int shift = 24; shift >= 0; shift -= 8) out.push_back(count >> shift & 255); }
Bytes Framer::frame(const Bytes &data) {
    Bytes out;
    out.reserve(data.size() + 4);
    size(out, data.size());
    out.insert(out.end(), data.begin(), data.end());
    return out;
}
static size_t coming(const Bytes &rest) { return size_t(rest[0]) << 24 | rest[1] << 16 | rest[2] << 8 | rest[3]; }
bool Framer::add(const uint8_t *data, size_t count) {
    if (rest.size() + count > 2 * MOST) return false;
    rest.insert(rest.end(), data, data + count);
    return rest.size() < 4 || coming(rest) <= MOST;
}
bool Framer::next(Bytes &out) {
    if (rest.size() < 4 || coming(rest) > MOST || rest.size() < 4 + coming(rest)) return false;
    size_t long_ = coming(rest);
    out.assign(rest.begin() + 4, rest.begin() + 4 + long_);
    rest.erase(rest.begin(), rest.begin() + 4 + long_);
    return true;
}

// MARK: Keys

static bool mac(const Bytes &key, const Bytes &data, uint8_t out[32]) {
    psa_key_attributes_t how = PSA_KEY_ATTRIBUTES_INIT;
    psa_set_key_type(&how, PSA_KEY_TYPE_HMAC);
    psa_set_key_usage_flags(&how, PSA_KEY_USAGE_SIGN_MESSAGE);
    psa_set_key_algorithm(&how, PSA_ALG_HMAC(PSA_ALG_SHA_256));
    psa_key_id_t id = 0;
    size_t made = 0;
    if (psa_import_key(&how, key.data(), key.size(), &id) != PSA_SUCCESS) return false;
    auto went = psa_mac_compute(id, PSA_ALG_HMAC(PSA_ALG_SHA_256), data.data(), data.size(), out, 32, &made);
    psa_destroy_key(id);
    return went == PSA_SUCCESS && made == 32;
}
/// Lengths first, so no two different lists of parts can look the same.
static Bytes sign(const Bytes &shared, std::initializer_list<Bytes> parts) {
    Bytes all, out(32);
    for (auto &part : parts) { size(all, part.size()); all.insert(all.end(), part.begin(), part.end()); }
    return mac(shared, all, out.data()) ? out : Bytes();
}
static bool same(const Bytes &a, const Bytes &b) {
    if (a.empty() || a.size() != b.size()) return false;
    uint8_t apart = 0;
    for (size_t at = 0; at < a.size(); at++) apart |= a[at] ^ b[at];
    return apart == 0;
}
static psa_key_id_t cipher(const Bytes &half, const std::string &way, const Bytes &phone, const Bytes &theirs, bool isOut) {
    // HKDF's second step. One round of it is all 32 bytes need.
    Bytes info = bytes(way);
    info.insert(info.end(), phone.begin(), phone.end());
    info.insert(info.end(), theirs.begin(), theirs.end());
    info.push_back(1);
    uint8_t key[32];
    psa_key_id_t id = 0;
    if (!mac(half, info, key)) return 0;
    psa_key_attributes_t how = PSA_KEY_ATTRIBUTES_INIT;
    psa_set_key_type(&how, PSA_KEY_TYPE_AES);
    psa_set_key_bits(&how, 256);
    psa_set_key_usage_flags(&how, isOut ? PSA_KEY_USAGE_ENCRYPT : PSA_KEY_USAGE_DECRYPT);
    psa_set_key_algorithm(&how, PSA_ALG_GCM);
    if (psa_import_key(&how, key, 32, &id) != PSA_SUCCESS) id = 0;
    memset(key, 0, 32);
    return id;
}

Line::~Line() { for (auto id : { secret, out, back }) if (id) psa_destroy_key(id); }

static std::string words(const std::string &device, const Bytes &key, const Bytes &proof) {
    JsonDocument all;
    all["device"] = device;
    all["key"] = base64(key.data(), key.size());
    all["proof"] = base64(proof.data(), proof.size());
    std::string out;
    serializeJson(all, out);
    return out;
}
std::string Line::hello(const Home &home, const Bytes &key) {
    if (psa_crypto_init() != PSA_SUCCESS || secret) return "";
    (shared = key, device = home.device);
    psa_key_attributes_t how = PSA_KEY_ATTRIBUTES_INIT;
    psa_set_key_type(&how, PSA_KEY_TYPE_ECC_KEY_PAIR(PSA_ECC_FAMILY_MONTGOMERY));
    psa_set_key_bits(&how, 255);
    psa_set_key_usage_flags(&how, PSA_KEY_USAGE_DERIVE);
    psa_set_key_algorithm(&how, PSA_ALG_ECDH);
    psa_key_id_t id = 0;
    size_t made = 0;
    mine.assign(32, 0);
    if (psa_generate_key(&how, &id) != PSA_SUCCESS) return "";
    secret = id;
    if (psa_export_public_key(id, mine.data(), 32, &made) != PSA_SUCCESS || made != 32) return "";
    Bytes proof = sign(shared, { bytes(PHONE), bytes(device), mine });
    return proof.empty() ? "" : words(device, mine, proof);
}
bool Line::finish(const std::string &answer) {
    JsonDocument all;
    if (!secret || out || deserializeJson(all, answer)) return false;
    theirs = unbase64(all["key"] | "");
    if (theirs.size() != 32 || !same(sign(shared, { bytes(MAC), bytes(device), mine, theirs }), unbase64(all["proof"] | ""))) return false;
    Bytes both(32), half(32);
    size_t made = 0;
    bool went = psa_raw_key_agreement(PSA_ALG_ECDH, secret, theirs.data(), 32, both.data(), 32, &made) == PSA_SUCCESS && made == 32;
    psa_destroy_key(secret);
    secret = 0;
    // A key that makes every secret the same is no key.
    if (!went || both == Bytes(32) || !mac(shared, both, half.data())) return false;
    out = cipher(half, PHONE, mine, theirs, true);
    back = cipher(half, MAC, mine, theirs, false);
    std::fill(both.begin(), both.end(), 0);
    std::fill(half.begin(), half.end(), 0);
    return out && back;
}
static void nonce(uint64_t count, uint8_t iv[12]) { memset(iv, 0, 12); for (int at = 0; at < 8; at++) iv[11 - at] = count >> 8 * at & 255; }
bool Line::seal(const Bytes &clear, Bytes &made) {
    uint8_t iv[12];
    nonce(sent++, iv);
    size_t count = 0;
    made.resize(clear.size() + 16);
    return out && psa_aead_encrypt(out, PSA_ALG_GCM, iv, 12, nullptr, 0, clear.data(), clear.size(), made.data(), made.size(), &count) == PSA_SUCCESS && count == made.size();
}
bool Line::open(const Bytes &sealed, Bytes &clear) {
    if (!back || sealed.size() < 17) return false;
    uint8_t iv[12];
    nonce(received++, iv);
    size_t count = 0;
    clear.resize(sealed.size() - 16);
    return psa_aead_decrypt(back, PSA_ALG_GCM, iv, 12, nullptr, 0, sealed.data(), sealed.size(), clear.data(), clear.size(), &count) == PSA_SUCCESS && count == clear.size();
}
}
