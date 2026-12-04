#include "CloudPrint.hpp"
#include "cloud_helpers.inc"
#include <regex>

namespace tablet::cloud {
thread_local Cancelled cancellation;
namespace {
thread_local const SigningIdentity* identity = nullptr;
struct Scope {
    Scope(const SigningIdentity& id, Cancelled cancel) { identity = &id; cancellation = std::move(cancel); }
    ~Scope() { identity = nullptr; cancellation = {}; }
};
void checkCancel() {
    if (isCancelled()) throw std::runtime_error("Cloud-Übertragung abgebrochen. Es wurde kein Druckstart gesendet.");
}
std::string required(const Json& r, const char* key) {
    if (!r.contains(key) || !r[key].is_string()) throw std::runtime_error("Cloud-Auftrag ist unvollständig.");
    auto text = r[key].get<std::string>();
    if (text.empty() || text.size() > 4096) throw std::runtime_error("Cloud-Auftrag enthält einen ungültigen Wert.");
    return text;
}
std::string modelName(std::string name) {
    std::string out;
    for (unsigned char c : name) if (std::isalnum(c)) out += char(std::toupper(c));
    const std::string prefix = "BAMBULAB";
    if (out.rfind(prefix, 0) == 0) out.erase(0, prefix.size());
    if (out == "X1CARBON") out = "X1C";
    return out;
}
Json responseJson(const obn::http::Response& response, const char* stage) {
    if (!response.error.empty() || !obn::status_ok(response.status_code))
        throw std::runtime_error(std::string(stage) + " fehlgeschlagen (HTTP " + std::to_string(response.status_code) + ").");
    auto data = Json::parse(response.body, nullptr, false);
    if (!data.is_object()) throw std::runtime_error(std::string(stage) + ": ungültige Cloud-Antwort.");
    return data;
}
void requireFile(const std::string& path) {
    std::error_code ec;
    auto size = std::filesystem::file_size(path, ec);
    if (ec || size < 4 || size > 512 * 1024 * 1024 || !std::filesystem::is_regular_file(path))
        throw std::runtime_error("Druckpaket fehlt oder überschreitet 512 MB. Bitte erneut slicen.");
    std::ifstream file(path, std::ios::binary); char magic[4]{}; file.read(magic, 4);
    if (std::string(magic, 4) != std::string("PK\3\4", 4)) throw std::runtime_error("Druckpaket ist keine 3MF-Datei.");
}
}
bool isCancelled() { return cancellation && cancellation(); }
std::map<std::string, std::string> headers(const std::string& token, const std::string& uid) {
    auto result = obn::cloud::bbl_headers(token, uid);
    // OBN documents that cloud printing rejects its default client name.
    // Retain OBN's same OS headers for upload AND dispatch.
    result["X-BBL-Client-Name"] = "BambuStudio";
    return result;
}
bool addPopHeaders(std::map<std::string, std::string>& values) {
    if (!identity) throw std::runtime_error("Cloud-Signaturschlüssel fehlt.");
    identity->addHeaders(values); return true;
}
obn::http::Response perform(const obn::http::Request& request) {
    checkCancel();
    return obn::http::perform(request);
}
obn::http::Response getJson(const std::string& url, const std::map<std::string, std::string>& values) {
    obn::http::Request request; request.url = url; request.headers = values;
    return tablet::cloud::perform(request);
}

Json print(const Json& request, Progress progress, Cancelled cancelled, std::function<void()> prepareDevice) {
    SigningIdentity signer(request.at("signing"));
    Scope scope(signer, std::move(cancelled));
    const auto token = required(request, "accessToken"), uid = required(request, "uid");
    const auto deviceId = required(request, "deviceId"), expectedModel = required(request, "printerModel");
    const auto path = required(request, "path");
    requireFile(path);
    if (!std::regex_match(deviceId, std::regex("[A-Za-z0-9_-]+"))) throw std::runtime_error("Ungültige Druckerkennung.");
    const auto api = obn::cloud::api_host(request.value("region", "GLOBAL") == "CN" ? "CN" : "GLOBAL");
    progress("checking", 0);
    // Refresh membership and online state before uploading any user geometry.
    auto bound = responseJson(getJson(api + "/v1/iot-service/api/user/bind", headers(token, uid)), "Druckerprüfung");
    Json device;
    for (const auto& candidate : bound.value("devices", Json::array()))
        if (candidate.value("dev_id", "") == deviceId) { device = candidate; break; }
    if (device.is_null()) throw std::runtime_error("Der Drucker gehört nicht mehr zur angemeldeten Cloud-Sitzung.");
    if (!device.value("online", false)) throw std::runtime_error("Der Cloud-Drucker ist offline.");
    if (modelName(device.value("dev_product_name", "")) != modelName(expectedModel))
        throw std::runtime_error("Das Druckprofil passt nicht zum Cloud-Druckermodell oder das Modell ist unbekannt.");
    const auto status = device.value("print_status", "");
    if (status == "RUNNING" || status == "PREPARE" || status == "PAUSE" || status == "SLICING")
        throw std::runtime_error("Der Drucker meldet einen laufenden Auftrag.");
    checkCancel();
    if (prepareDevice) { progress("printerCertificate", .02); prepareDevice(); }

    BBL::PrintParams params{};
    params.dev_id = deviceId; params.filename = path; params.plate_index = 1;
    params.project_name = required(request, "name"); params.task_name = params.project_name;
    params.task_bed_type = request.value("bedType", "auto");
    params.task_bed_leveling = request.value("bedLeveling", true);
    params.task_flow_cali = request.value("flowCalibration", false);
    auto mapping = request.value("amsMapping", Json::array());
    if (!mapping.is_array() || mapping.size() > 16) throw std::runtime_error("Ungültige AMS-Zuordnung.");
    for (const auto& slot : mapping) if (!slot.is_number_integer() || slot.get<int>() < 0 || slot.get<int>() > 65535)
        throw std::runtime_error("Ungültige AMS-Zuordnung.");
    params.task_use_ams = !mapping.empty(); params.ams_mapping = mapping.empty() ? "" : mapping.dump();
    const auto md5 = obn::md5_file_hex_upper(path);
    if (md5.empty()) throw std::runtime_error("Druckpaket konnte nicht geprüft werden.");
    auto update = [](int stage, int code, const std::string&) {
        if (stage == BBL::PrintingStageERROR)
            throw std::runtime_error("Cloud-Übertragung fehlgeschlagen (OBN " + std::to_string(code) + "). Anmeldung und Internetverbindung prüfen.");
    };
    auto checked = [&](int rc) {
        checkCancel();
        if (rc) throw std::runtime_error("Cloud-Übertragung fehlgeschlagen (OBN " + std::to_string(rc) + ").");
    };
    obn::ProjectInfo project;
    progress("project", .03);
    checked(obn::create_project(api, token, uid, params.project_name, &project, update));
    if (project.model_id.empty() || project.profile_id.empty() || project.upload_ticket.empty() ||
        !std::regex_match(project.profile_id, std::regex("[0-9]+")) ||
        !std::regex_match(project.project_id, std::regex("[A-Za-z0-9_-]+")))
        throw std::runtime_error("Die Cloud hat unvollständige Projektkennungen geliefert.");

    // Upstream explicitly permits using the full 3MF for the config upload.
    // Avoid a lossy synthetic metadata archive; both uploads stream from disk.
    progress("configUpload", .08);
    auto response = uploadFile(project.upload_url, path, [&](double p) { progress("configUpload", .08 + p * .3); });
    checkCancel();
    if (!response.error.empty() || !obn::status_ok(response.status_code))
        throw std::runtime_error("Cloud-Konfigurationsupload fehlgeschlagen (HTTP " + std::to_string(response.status_code) + ").");
    checked(obn::notify_upload(api, token, uid, project.upload_ticket, std::filesystem::path(path).filename().string(), update));
    progress("processing", .4);
    checked(obn::poll_upload(api, token, uid, project.upload_ticket, update, cancellation));
    std::string url;
    checked(obn::get_upload_url(api, token, uid, project.model_id + "_" + project.profile_id + "_1.3mf", &url, update));
    progress("modelUpload", .45);
    response = uploadFile(url, path, [&](double p) { progress("modelUpload", .45 + p * .45); });
    checkCancel();
    if (!response.error.empty() || !obn::status_ok(response.status_code))
        throw std::runtime_error("Cloud-Druckdateiupload fehlgeschlagen (HTTP " + std::to_string(response.status_code) + ").");
    checked(obn::patch_project(api, token, uid, project.project_id, project.profile_id, md5, 1, url, update));
    checkCancel();

    obn::http::Request dispatch;
    dispatch.method = obn::http::Method::POST;
    dispatch.url = api + "/v1/user-service/my/task";
    dispatch.headers = headers(token, uid); addPopHeaders(dispatch.headers);
    dispatch.body = obn::build_task_body(params, project.project_id, project.model_id, project.profile_id, false);
    dispatch.timeout_s = 60;
    progress("dispatching", .96);
    // Exactly one POST. Once it starts, cancellation/timeout can no longer prove
    // that the remote printer did not start. Never retry or send extra MQTT.
    const Json base = {{"projectId", project.project_id}, {"deviceId", deviceId}};
    auto result = base;
    try { response = obn::http::perform(dispatch); }
    catch (...) { result["outcome"] = "unknown"; progress("unknown", 1); return result; }
    if (!response.error.empty() || response.status_code >= 500) {
        result["outcome"] = "unknown"; progress("unknown", 1); return result;
    }
    if (!obn::status_ok(response.status_code)) {
        throw std::runtime_error("Cloud-Druckstart abgelehnt (HTTP " + std::to_string(response.status_code) +
            "). Bei 401/403: Anmeldung, Berechtigung und Annahme des Slicer-Zertifikats prüfen. Kein automatischer Neuversuch.");
    }
    const auto task = Json::parse(response.body, nullptr, false);
    if (!task.is_object() || !task.contains("id") || !(task["id"].is_string() || task["id"].is_number_integer())) {
        result["outcome"] = "unknown"; progress("unknown", 1); return result;
    }
    const std::string id = task["id"].is_string() ? task["id"].get<std::string>() : task["id"].dump();
    if (id.empty() || id == "0") { result["outcome"] = "unknown"; progress("unknown", 1); return result; }
    result["outcome"] = "submitted"; result["taskId"] = id;
    progress("submitted", 1);
    return result;
}
}
