#pragma once

#include <atomic>
#include <functional>
#include <mutex>
#include <string>
#include <thread>

// Minimaler WebSocket-Server nur für 127.0.0.1 und genau eine Verbindung (die NUI des Spiels)
class WsServer {
public:
    using MessageHandler = std::function<void(const std::string&)>;
    using StateHandler = std::function<void(bool connected)>;

    bool Start(unsigned short port, MessageHandler onMessage, StateHandler onState);
    void Stop();
    bool Send(const std::string& text);

private:
    void AcceptLoop();
    void ServeClient(unsigned long long sock);
    bool Handshake(unsigned long long sock, std::string& leftover);

    std::atomic<bool> running_{false};
    unsigned long long listenSock_ = ~0ull;
    unsigned long long clientSock_ = ~0ull;
    std::mutex sendMutex_;
    std::thread thread_;
    MessageHandler onMessage_;
    StateHandler onState_;
};
