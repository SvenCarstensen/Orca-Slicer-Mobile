#pragma once
#include "obn/http_client.hpp"
#include <nlohmann/json.hpp>
#include <functional>
#include <memory>
#include <openssl/evp.h>

namespace tablet::cloud {
using Json = nlohmann::json;
using Progress = std::function<void(const std::string&, double)>;
using Cancelled = std::function<bool()>;

// Per-operation credentials: no process-wide OBN key cache, no PEM files on disk.
struct SigningIdentity {
    std::shared_ptr<EVP_PKEY> key;
    std::string certificationId;
    Json report;
    explicit SigningIdentity(const Json& pem);
    void addHeaders(std::map<std::string, std::string>& headers) const;
};
Json validateCredentials(const Json& pem);
Json print(const Json& request, Progress progress, Cancelled cancelled,
           std::function<void()> prepareDevice = {});

// Used by the upstream cloud helpers and by the platform HTTPS adapter.
extern thread_local Cancelled cancellation;
bool isCancelled();
obn::http::Response perform(const obn::http::Request& request);
obn::http::Response getJson(const std::string& url,
                          const std::map<std::string, std::string>& headers);
std::map<std::string, std::string> headers(const std::string& token,
                                         const std::string& uid);
bool addPopHeaders(std::map<std::string, std::string>& headers);
// Platform adapter streams from a file instead of keeping a second 3MF in RAM.
obn::http::Response uploadFile(const std::string& url, const std::string& path,
                               const std::function<void(double)>& progress);
}
