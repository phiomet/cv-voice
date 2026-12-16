#include "ws_server.h"

#include <winsock2.h>
#include <ws2tcpip.h>
#include <windows.h>
#include <bcrypt.h>

#include <algorithm>
#include <cctype>
#include <vector>

namespace {

constexpr size_t kMaxHeader = 8192;
constexpr size_t kMaxPayload = 256 * 1024;

std::string Base64(const unsigned char* data, size_t len) {
    static const char* chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    std::string out;
    for (size_t i = 0; i < len; i += 3) {
        unsigned v = data[i] << 16 | (i + 1 < len ? data[i + 1] << 8 : 0) | (i + 2 < len ? data[i + 2] : 0);
        out += chars[(v >> 18) & 63];
        out += chars[(v >> 12) & 63];
        out += i + 1 < len ? chars[(v >> 6) & 63] : '=';
        out += i + 2 < len ? chars[v & 63] : '=';
    }
    return out;
}

bool Sha1(const std::string& input, unsigned char out[20]) {
    return BCryptHash(BCRYPT_SHA1_ALG_HANDLE, nullptr, 0, (PUCHAR)input.data(), (ULONG)input.size(), out, 20) == 0;
}

std::string HeaderValue(const std::string& request, const std::string& name) {
    std::string lower = request;
    std::transform(lower.begin(), lower.end(), lower.begin(), [](unsigned char c) { return (char)std::tolower(c); });
    auto pos = lower.find("\r\n" + name + ":");
    if (pos == std::string::npos) {
        return {};
    }
    pos += name.size() + 3;
    auto end = request.find("\r\n", pos);
    std::string value = request.substr(pos, end - pos);
    value.erase(0, value.find_first_not_of(" \t"));
    value.erase(value.find_last_not_of(" \t") + 1);
    return value;
}

// Nur die Spiel-NUI darf sich verbinden, keine beliebige Webseite im Browser
bool OriginAllowed(const std::string& origin) {
    return origin.rfind("https://cfx-nui-", 0) == 0 || origin.rfind("nui://", 0) == 0;
}

bool SendAll(SOCKET s, const char* data, size_t len) {
    while (len > 0) {
        int n = send(s, data, (int)std::min<size_t>(len, 1 << 20), 0);
        if (n <= 0) {
            return false;
        }
        data += n;
        len -= n;
    }
    return true;
}

bool SendFrame(SOCKET s, unsigned char opcode, const std::string& payload) {
    std::string frame;
    frame += (char)(0x80 | opcode);
    if (payload.size() < 126) {
        frame += (char)payload.size();
    } else if (payload.size() < 65536) {
        frame += (char)126;
        frame += (char)(payload.size() >> 8);
        frame += (char)(payload.size() & 0xff);
    } else {
        frame += (char)127;
        for (int i = 7; i >= 0; --i) {
            frame += (char)((unsigned long long)payload.size() >> (i * 8));
        }
    }
    frame += payload;
    return SendAll(s, frame.data(), frame.size());
}

}  // namespace

bool WsServer::Start(unsigned short port, MessageHandler onMessage, StateHandler onState) {
    WSADATA wsa;
    if (WSAStartup(MAKEWORD(2, 2), &wsa) != 0) {
        return false;
    }
    SOCKET s = socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
    if (s == INVALID_SOCKET) {
        return false;
    }
    BOOL exclusive = TRUE;
    setsockopt(s, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, (const char*)&exclusive, sizeof(exclusive));
    sockaddr_in addr{};
    addr.sin_family = AF_INET;
    addr.sin_port = htons(port);
    inet_pton(AF_INET, "127.0.0.1", &addr.sin_addr);
    if (bind(s, (sockaddr*)&addr, sizeof(addr)) != 0 || listen(s, 4) != 0) {
        closesocket(s);
        return false;
    }
    listenSock_ = s;
    onMessage_ = std::move(onMessage);
    onState_ = std::move(onState);
    running_ = true;
    thread_ = std::thread(&WsServer::AcceptLoop, this);
    return true;
}

void WsServer::Stop() {
    running_ = false;
    if (listenSock_ != ~0ull) {
        closesocket((SOCKET)listenSock_);
        listenSock_ = ~0ull;
    }
    {
        std::lock_guard lock(sendMutex_);
        if (clientSock_ != ~0ull) {
            shutdown((SOCKET)clientSock_, SD_BOTH);
        }
    }
    if (thread_.joinable()) {
        thread_.join();
    }
    WSACleanup();
}

bool WsServer::Send(const std::string& text) {
    std::lock_guard lock(sendMutex_);
    if (clientSock_ == ~0ull) {
        return false;
    }
    return SendFrame((SOCKET)clientSock_, 0x1, text);
}

void WsServer::AcceptLoop() {
    while (running_) {
        SOCKET c = accept((SOCKET)listenSock_, nullptr, nullptr);
        if (c == INVALID_SOCKET) {
            continue;
        }
        ServeClient(c);
    }
}

bool WsServer::Handshake(unsigned long long sock, std::string& leftover) {
    SOCKET s = (SOCKET)sock;
    std::string request;
    char buf[2048];
    while (request.find("\r\n\r\n") == std::string::npos) {
        int n = recv(s, buf, sizeof(buf), 0);
        if (n <= 0 || request.size() + n > kMaxHeader) {
            return false;
        }
        request.append(buf, n);
    }
    auto headerEnd = request.find("\r\n\r\n") + 4;
    leftover = request.substr(headerEnd);
    request.resize(headerEnd);

    std::string key = HeaderValue(request, "sec-websocket-key");
    if (key.empty() || !OriginAllowed(HeaderValue(request, "origin"))) {
        const char* deny = "HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\nConnection: close\r\n\r\n";
        SendAll(s, deny, strlen(deny));
        return false;
    }
    unsigned char digest[20];
    if (!Sha1(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11", digest)) {
        return false;
    }
    std::string response = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: " +
                           Base64(digest, 20) + "\r\n\r\n";
    return SendAll(s, response.data(), response.size());
}

void WsServer::ServeClient(unsigned long long sock) {
    SOCKET s = (SOCKET)sock;
    std::string buffer;
    if (!Handshake(sock, buffer)) {
        closesocket(s);
        return;
    }
    {
        std::lock_guard lock(sendMutex_);
        clientSock_ = sock;
    }
    onState_(true);

    std::string message;
    char buf[8192];
    bool open = true;
    while (open && running_) {
        // Frames aus dem Puffer abarbeiten, bis ein unvollständiger übrig bleibt
        while (true) {
            if (buffer.size() < 2) {
                break;
            }
            auto b = (const unsigned char*)buffer.data();
            bool fin = b[0] & 0x80;
            unsigned char opcode = b[0] & 0x0f;
            bool masked = b[1] & 0x80;
            unsigned long long len = b[1] & 0x7f;
            size_t pos = 2;
            if (len == 126) {
                if (buffer.size() < 4) break;
                len = (b[2] << 8) | b[3];
                pos = 4;
            } else if (len == 127) {
                if (buffer.size() < 10) break;
                len = 0;
                for (int i = 0; i < 8; ++i) len = (len << 8) | b[2 + i];
                pos = 10;
            }
            if (!masked || len > kMaxPayload) {
                open = false;
                break;
            }
            if (buffer.size() < pos + 4 + len) break;
            const unsigned char* mask = b + pos;
            pos += 4;
            std::string payload(buffer, pos, (size_t)len);
            for (size_t i = 0; i < payload.size(); ++i) payload[i] ^= mask[i % 4];
            buffer.erase(0, pos + (size_t)len);

            if (opcode == 0x8) {
                std::lock_guard lock(sendMutex_);
                SendFrame(s, 0x8, {});
                open = false;
                break;
            }
            if (opcode == 0x9) {
                std::lock_guard lock(sendMutex_);
                SendFrame(s, 0xA, payload);
                continue;
            }
            if (opcode == 0x1 || opcode == 0x0) {
                message += payload;
                if (message.size() > kMaxPayload) {
                    open = false;
                    break;
                }
                if (fin) {
                    onMessage_(message);
                    message.clear();
                }
            }
        }
        if (!open) break;
        int n = recv(s, buf, sizeof(buf), 0);
        if (n <= 0) break;
        buffer.append(buf, n);
    }

    {
        std::lock_guard lock(sendMutex_);
        clientSock_ = ~0ull;
    }
    closesocket(s);
    onState_(false);
}
