#include "obn/cloud_auth.hpp"
#include "obn/cloud_session.hpp"
#include "obn/http_client.hpp"
#include "obn/mqtt_seq.hpp"
#include "CloudPrint.hpp"
#include <atomic>
#include <nlohmann/json.hpp>
#include <mutex>
#include <memory>
#include <set>
#include <thread>
#include <chrono>
using json=nlohmann::json;
namespace {
std::mutex cloudControl,cloudStateLock;
std::unique_ptr<obn::CloudSession> cloud;
std::mutex cancelLock;
std::set<std::string> cancelledJobs;
std::string cloudUid;
json securityReplies=json::object();
bool cancelled(const std::string& id) {
    std::lock_guard<std::mutex> l(cancelLock);return cancelledJobs.count(id)!=0;
}
void prepareDevice(const json& r) {
    const auto id=r.at("deviceId").get<std::string>(), jobId=r.at("jobId").get<std::string>();
    if(!cloud || !cloud->is_connected() || cloudUid!=r.at("uid").get<std::string>())
        throw std::runtime_error("Bitte die Cloud-Druckerliste neu laden und die Verbindung abwarten.");
    const auto seq=obn::next_mqtt_seq_id();
    {std::lock_guard<std::mutex> l(cloudStateLock);securityReplies.erase(id);}
    // OBN Agent::request_app_cert_install. Only public certificate + CRL go to
    // the printer, never the private key. There is NO MQTT print command.
    json payload={{"security",{{"sequence_id",seq},{"command","app_cert_install"},
        {"app_cert",r.at("signing").at("certificate")},{"crl",r.at("signing").at("crl")},
        {"c_type","studio"},{"c_capability",1}}}};
    if(cloud->publish(id,payload.dump(),0))throw std::runtime_error("Drucker-Zertifikat konnte nicht über die Cloud eingerichtet werden.");
    const auto deadline=std::chrono::steady_clock::now()+std::chrono::seconds(15);
    while(std::chrono::steady_clock::now()<deadline) {
        if(cancelled(jobId))throw std::runtime_error("Cloud-Übertragung abgebrochen.");
        {
            std::lock_guard<std::mutex> l(cloudStateLock);
            if(securityReplies.contains(id)) {
                const auto& reply=securityReplies[id];
                auto sequence=reply.value("sequence_id",json());
                if(sequence==seq || (sequence.is_number_integer() && sequence.dump()==seq)) {
                    if(reply.value("result","")=="SUCCESS")return;
                    throw std::runtime_error("Der Drucker hat das Slicer-Zertifikat abgelehnt. Bitte Zertifikate und Firmware prüfen.");
                }
            }
        }
        std::this_thread::sleep_for(std::chrono::milliseconds(100));
    }
    throw std::runtime_error("Keine Bestätigung des Slicer-Zertifikats vom Drucker. Es wurde kein Druck gestartet.");
}
json state={{"connection","disconnected"},{"devices",json::object()}};
std::string region(const json& r) {return r.value("region","GLOBAL")=="CN" ? "CN" : "GLOBAL";}
json auth(const obn::cloud::AuthResult& a) {
    if(!a.ok) throw std::runtime_error("Cloud-Anmeldung fehlgeschlagen (HTTP "+std::to_string(a.http_status)+"). Bitte erneut anmelden.");
    return {{"accessToken",a.access_token},{"refreshToken",a.refresh_token},{"expiresIn",a.expires_in},{"refreshExpiresIn",a.refresh_expires_in}};
}
json execute(const json& r) {
    std::string op=r.at("operation");
    if(op=="poll") {std::lock_guard<std::mutex> l(cloudStateLock);return state;}
    if(op=="cancelPrint") {
        std::lock_guard<std::mutex> l(cancelLock);
        cancelledJobs.insert(r.at("jobId").get<std::string>());return json::object();
    }
    if(op=="validateSigning") return tablet::cloud::validateCredentials(r.at("signing"));
    std::lock_guard<std::mutex> c(cloudControl);
    if(op=="print") {
        const auto jobId=r.at("jobId").get<std::string>();
        auto progress=[](const std::string& stage,double value) {
            std::lock_guard<std::mutex> l(cloudStateLock);
            state["transfer"]={{"stage",stage},{"progress",value}};
        };
        progress("checking",0);
        try {
            auto result=tablet::cloud::print(r,progress,[&]{return cancelled(jobId);},[&]{prepareDevice(r);});
            std::lock_guard<std::mutex> l(cloudStateLock);state["lastPrint"]=result;return result;
        } catch(const std::exception& e) {
            const bool stopped=cancelled(jobId);progress(stopped ? "cancelled" : "failed",0);
            return {{"outcome",stopped?"cancelled":"failed"},{"reason",e.what()}};
        }
    }
    if(op=="ticket") return auth(obn::cloud::login_with_ticket(region(r),r.at("ticket")));
    if(op=="refresh") return auth(obn::cloud::refresh_token(region(r),r.at("accessToken"),r.at("refreshToken")));
    if(op=="profile") {
        auto p=obn::cloud::get_profile(region(r),r.at("accessToken"));
        if(!p.ok || p.user_id.empty())throw std::runtime_error("Cloud-Profil konnte nicht geladen werden (HTTP "+std::to_string(p.http_status)+").");
        return {{"uid",p.user_id},{"name",p.nick_name.empty()?p.user_name:p.nick_name},{"account",p.account}};
    }
    if(op=="history") {
        const int offset=r.value("offset",0),limit=r.value("limit",20);
        const auto device=r.value("deviceId",std::string{});
        if(offset<0 || offset>100000 || limit<1 || limit>50 || device.size()>128)throw std::runtime_error("Ungültige Verlaufsabfrage.");
        auto url=obn::cloud::api_host(region(r))+"/v1/user-service/my/tasks?limit="+std::to_string(limit)+"&offset="+std::to_string(offset)+"&status=0";
        if(!device.empty())url+="&deviceId="+obn::http::url_encode(device);
        const auto response=obn::http::get_json(url,obn::cloud::bbl_headers(r.at("accessToken"),r.value("uid","")));
        if(!response.error.empty() || response.status_code!=200)throw std::runtime_error("Cloud-Druckverlauf konnte nicht geladen werden (HTTP "+std::to_string(response.status_code)+").");
        const auto data=json::parse(response.body);
        if(!data.value("hits",json::array()).is_array())throw std::runtime_error("Ungültiger Cloud-Druckverlauf.");
        return {{"hits",data.value("hits",json::array())},{"total",data.value("total",0)}};
    }
    if(op=="devices") {
        auto response=obn::http::get_json(obn::cloud::api_host(region(r))+"/v1/iot-service/api/user/bind",obn::cloud::bbl_headers(r.at("accessToken"),r.value("uid","")));
        if(!response.error.empty() || response.status_code!=200)throw std::runtime_error("Cloud-Druckerliste konnte nicht geladen werden (HTTP "+std::to_string(response.status_code)+").");
        auto data=json::parse(response.body);return {{"devices",data.value("devices",json::array())}};
    }
    if(op=="disconnect" || op=="logout") {
        cloud.reset(); {std::lock_guard<std::mutex> l(cloudStateLock);state={{"connection","disconnected"},{"devices",json::object()}};}
        if(op=="logout")return {{"revoked",obn::cloud::logout(region(r),r.at("accessToken"),r.value("refreshToken",""))}};
        return json::object();
    }
    if(op=="connect") {
        cloud.reset();cloud=std::make_unique<obn::CloudSession>();cloudUid=r.at("uid");
        {std::lock_guard<std::mutex> l(cloudStateLock);state={{"connection","connecting"},{"devices",json::object()}};}
        cloud->configure(region(r),r.at("uid"),r.at("accessToken"),r.at("ca"));
        int rc=cloud->start([](int status,int reason,std::string) {
            std::lock_guard<std::mutex> l(cloudStateLock);state["connection"]=status==0 ? "connected" : "disconnected";state["reason"]=reason;
        },[](std::string id,std::string payload) {
            if(payload.size()>4*1024*1024)return;
            auto data=json::parse(payload,nullptr,false);if(!data.is_object())return;
            std::lock_guard<std::mutex> l(cloudStateLock);state["devices"][id].merge_patch(data);
            if(data.contains("security") && data["security"].value("command","")=="app_cert_install")securityReplies[id]=data["security"];
        });
        if(rc)throw std::runtime_error("Cloud-MQTT konnte nicht gestartet werden.");
        cloud->add_subscribe(r.at("devices").get<std::vector<std::string>>());
        return json::object();
    }
    throw std::runtime_error("Unknown cloud operation");
}
}
extern "C" __attribute__((visibility("default"))) const char* bs_cloud(const char* request) {
    static thread_local std::string result;
    try {result=json({{"result",execute(json::parse(request))}}).dump();}
    catch(const std::exception& e){result=json({{"error",e.what()}}).dump();}
    return result.c_str();
}
