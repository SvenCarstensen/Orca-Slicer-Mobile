#pragma once
#include <nlohmann/json.hpp>
#include <stdexcept>
#include <algorithm>
#include <string>
namespace tablet::ams {
using Json=nlohmann::json;
inline int number(const Json& value,int fallback=-1) {
    try {
        if(value.is_number_integer())return value.get<int>();
        if(value.is_string()) {const auto s=value.get<std::string>();size_t n=0;int v=std::stoi(s,&n);if(n==s.size())return v;}
    } catch(...) {}
    return fallback;
}
inline int hexByte(const Json& value) {
    if(!value.is_string())return -1;
    auto s=value.get<std::string>();if(s.empty())return -1;
    if(s.size()>2)s=s.substr(s.size()-2);
    if(s.find_first_not_of("0123456789abcdefABCDEF")!=std::string::npos)return -1;
    return std::stoi(s,nullptr,16);
}
inline Json dryers(const Json& print) {
    Json result=Json::array();
    const int flags=hexByte(print.value("fun2",Json()));
    const bool remote=flags>=0 && (flags&32);
    const auto ams=print.value("ams",Json::object());
    if(!ams.is_object())return result;
    const auto units=ams.value("ams",Json::array());if(!units.is_array())return result;
    for(const auto& unit:units) {
        if(!unit.is_object())continue;
        int id=number(unit.value("id",Json())), info=hexByte(unit.value("info",Json()));
        if(id<0||id>254)continue;
        const int type=info<0?0:info&15,status=info<0?-1:(info>>4)&15;
        const bool supported=(type==3||type==4)&&remote;
        std::string reason;
        if(type!=3&&type!=4)reason="No supported AMS dryer detected (AMS 2 Pro / AMS HT).";
        else if(!remote)reason="The printer firmware does not report remote drying control.";
        else if(status!=0)reason="Drying is active or not ready to start yet.";
        else {
            const auto code=print.value("gcode_state",std::string{});
            if(code!="IDLE"&&code!="FINISH"&&code!="FAILED")reason="Start drying only while the printer is idle.";
            const auto errors=unit.value("dry_sf_reason",Json::array());
            if(errors.is_array()&&!errors.empty()) {
                static const char* labels[]={"AMS is being used for a print","Insufficient power supply","AMS is busy","Filament at the AMS outlet","Drying is starting","Unavailable in 2D mode","Drying is already running","Firmware update in progress","Connect an external AMS power supply","Drying is stopping","Manually unload filament from the AMS outlet"};
                reason="Printer message: ";
                for(size_t i=0;i<errors.size()&&i<16;++i) {
                    if(i)reason+=" · ";const int code=number(errors[i]);
                    reason+=code>=0&&code<=10 ? labels[code] : "Unknown blocking reason";
                }
            }
        }
        const auto settings=unit.value("dry_setting",Json::object());
        result.push_back({{"id",id},{"name",type==3?"AMS 2 Pro":type==4?"AMS HT":"AMS"},
          {"supported",supported},{"startable",reason.empty()},{"reason",reason},{"status",status},
          {"minTemp",45},{"maxTemp",type==3?65:85},{"temperature",unit.value("temp",Json())},
          {"humidity",unit.value("humidity_raw",Json())},{"minutes",number(unit.value("dry_time",Json()),0)},
          {"settings",settings.is_object()?settings:Json::object()}});
    }
    return result;
}
inline Json command(const Json& request,const Json& print) {
    if(!request.at("ams").is_number_integer())throw std::runtime_error("Invalid AMS ID.");
    const int id=request.at("ams").get<int>();const bool enabled=request.at("enabled").get<bool>();
    const auto available=dryers(print);
    auto found=std::find_if(available.begin(),available.end(),[&](const Json& d){return d.at("id")==id;});
    if(found==available.end()||!found->at("supported").get<bool>())throw std::runtime_error("No remote drying control detected for this AMS.");
    Json body={{"command","ams_filament_drying"},{"ams_id",id},{"mode",0},{"filament",""},
      {"temp",0},{"duration",0},{"humidity",0},{"rotate_tray",false},{"cooling_temp",0},{"close_power_conflict",false}};
    if(enabled) {
        if(!found->at("startable").get<bool>())throw std::runtime_error(found->at("reason").get<std::string>());
        if(!request.at("temperature").is_number_integer()||!request.at("hours").is_number_integer())throw std::runtime_error("Enter temperature and hours as whole numbers.");
        const int temperature=request.at("temperature"),hours=request.at("hours");
        const auto filament=request.at("filament").get<std::string>();
        if(temperature<45||temperature>found->at("maxTemp").get<int>()||hours<1||hours>72)
          throw std::runtime_error("Temperature is outside the AMS range or duration is not between 1 and 72 hours.");
        if(filament.empty()||filament.size()>32||filament.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 -_")!=std::string::npos)
          throw std::runtime_error("Invalid material name for drying.");
        body.update({{"mode",1},{"zone_id",0},{"filament",filament},{"temp",temperature},{"duration",hours},{"cooling_temp",35}});
    }
    return body;
}
}
