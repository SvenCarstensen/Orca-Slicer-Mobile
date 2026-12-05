#include "obn/cloud_auth.hpp"
#include "obn/cloud_session.hpp"
#include "obn/http_client.hpp"
#include <nlohmann/json.hpp>
#include <mutex>
#include <memory>
using json=nlohmann::json;
namespace {
std::mutex cloudControl,cloudStateLock;
std::unique_ptr<obn::CloudSession> cloud;
json state={{"connection","disconnected"},{"devices",json::object()}};
std::string region(const json& r) {return r.value("region","GLOBAL")=="CN" ? "CN" : "GLOBAL";}
json auth(const obn::cloud::AuthResult& a) {
    if(!a.ok) throw std::runtime_error("Cloud sign-in failed (HTTP "+std::to_string(a.http_status)+"). Sign in again.");
    return {{"accessToken",a.access_token},{"refreshToken",a.refresh_token},{"expiresIn",a.expires_in},{"refreshExpiresIn",a.refresh_expires_in}};
}
json execute(const json& r) {
    std::string op=r.at("operation");
    if(op=="poll") {std::lock_guard<std::mutex> l(cloudStateLock);return state;}
    std::lock_guard<std::mutex> c(cloudControl);
    if(op=="ticket") return auth(obn::cloud::login_with_ticket(region(r),r.at("ticket")));
    if(op=="refresh") return auth(obn::cloud::refresh_token(region(r),r.at("accessToken"),r.at("refreshToken")));
    if(op=="profile") {
        auto p=obn::cloud::get_profile(region(r),r.at("accessToken"));
        if(!p.ok || p.user_id.empty())throw std::runtime_error("Could not load cloud profile (HTTP "+std::to_string(p.http_status)+").");
        return {{"uid",p.user_id},{"name",p.nick_name.empty()?p.user_name:p.nick_name},{"account",p.account}};
    }
    if(op=="history") {
        const int offset=r.value("offset",0),limit=r.value("limit",20);
        const auto device=r.value("deviceId",std::string{});
        if(offset<0 || offset>100000 || limit<1 || limit>50 || device.size()>128)throw std::runtime_error("Invalid history query.");
        auto url=obn::cloud::api_host(region(r))+"/v1/user-service/my/tasks?limit="+std::to_string(limit)+"&offset="+std::to_string(offset)+"&status=0";
        if(!device.empty())url+="&deviceId="+obn::http::url_encode(device);
        const auto response=obn::http::get_json(url,obn::cloud::bbl_headers(r.at("accessToken"),r.value("uid","")));
        if(!response.error.empty() || response.status_code!=200)throw std::runtime_error("Could not load cloud print history (HTTP "+std::to_string(response.status_code)+").");
        const auto data=json::parse(response.body);
        if(!data.value("hits",json::array()).is_array())throw std::runtime_error("Invalid cloud print history.");
        return {{"hits",data.value("hits",json::array())},{"total",data.value("total",0)}};
    }
    if(op=="devices") {
        auto response=obn::http::get_json(obn::cloud::api_host(region(r))+"/v1/iot-service/api/user/bind",obn::cloud::bbl_headers(r.at("accessToken"),r.value("uid","")));
        if(!response.error.empty() || response.status_code!=200)throw std::runtime_error("Could not load cloud printer list (HTTP "+std::to_string(response.status_code)+").");
        auto data=json::parse(response.body);return {{"devices",data.value("devices",json::array())}};
    }
    if(op=="disconnect" || op=="logout") {
        cloud.reset(); {std::lock_guard<std::mutex> l(cloudStateLock);state={{"connection","disconnected"},{"devices",json::object()}};}
        if(op=="logout")return {{"revoked",obn::cloud::logout(region(r),r.at("accessToken"),r.value("refreshToken",""))}};
        return json::object();
    }
    if(op=="connect") {
        cloud.reset();cloud=std::make_unique<obn::CloudSession>();
        {std::lock_guard<std::mutex> l(cloudStateLock);state={{"connection","connecting"},{"devices",json::object()}};}
        cloud->configure(region(r),r.at("uid"),r.at("accessToken"),r.at("ca"));
        int rc=cloud->start([](int status,int reason,std::string) {
            std::lock_guard<std::mutex> l(cloudStateLock);state["connection"]=status==0 ? "connected" : "disconnected";state["reason"]=reason;
        },[](std::string id,std::string payload) {
            if(payload.size()>4*1024*1024)return;
            auto data=json::parse(payload,nullptr,false);if(!data.is_object())return;
            std::lock_guard<std::mutex> l(cloudStateLock);state["devices"][id].merge_patch(data);
        });
        if(rc)throw std::runtime_error("Could not start cloud MQTT.");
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
