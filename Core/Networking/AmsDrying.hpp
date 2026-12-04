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
        if(type!=3&&type!=4)reason="Keine unterstützte AMS-Trocknung erkannt (AMS 2 Pro / AMS HT).";
        else if(!remote)reason="Die Drucker-Firmware meldet keine Fernsteuerung der Trocknung.";
        else if(status!=0)reason="Trocknung ist aktiv oder noch nicht startbereit.";
        else {
            const auto code=print.value("gcode_state",std::string{});
            if(code!="IDLE"&&code!="FINISH"&&code!="FAILED")reason="Trocknung erst bei ruhendem Drucker starten.";
            const auto errors=unit.value("dry_sf_reason",Json::array());
            if(errors.is_array()&&!errors.empty()) {
                static const char* labels[]={"AMS wird für einen Druck verwendet","Stromversorgung reicht nicht aus","AMS ist beschäftigt","Filament am AMS-Ausgang","Trocknung wird gestartet","Im 2D-Modus nicht verfügbar","Trocknung läuft bereits","Firmware-Aktualisierung läuft","Externes AMS-Netzteil anschließen","Trocknung wird beendet","Filament am AMS-Ausgang manuell entladen"};
                reason="Druckermeldung: ";
                for(size_t i=0;i<errors.size()&&i<16;++i) {
                    if(i)reason+=" · ";const int code=number(errors[i]);
                    reason+=code>=0&&code<=10 ? labels[code] : "Unbekannter Sperrgrund";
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
    if(!request.at("ams").is_number_integer())throw std::runtime_error("Ungültige AMS-Kennung.");
    const int id=request.at("ams").get<int>();const bool enabled=request.at("enabled").get<bool>();
    const auto available=dryers(print);
    auto found=std::find_if(available.begin(),available.end(),[&](const Json& d){return d.at("id")==id;});
    if(found==available.end()||!found->at("supported").get<bool>())throw std::runtime_error("Keine fernsteuerbare Trocknung für dieses AMS erkannt.");
    Json body={{"command","ams_filament_drying"},{"ams_id",id},{"mode",0},{"filament",""},
      {"temp",0},{"duration",0},{"humidity",0},{"rotate_tray",false},{"cooling_temp",0},{"close_power_conflict",false}};
    if(enabled) {
        if(!found->at("startable").get<bool>())throw std::runtime_error(found->at("reason").get<std::string>());
        if(!request.at("temperature").is_number_integer()||!request.at("hours").is_number_integer())throw std::runtime_error("Temperatur und Stunden als ganze Zahlen eingeben.");
        const int temperature=request.at("temperature"),hours=request.at("hours");
        const auto filament=request.at("filament").get<std::string>();
        if(temperature<45||temperature>found->at("maxTemp").get<int>()||hours<1||hours>72)
          throw std::runtime_error("Temperatur außerhalb des AMS-Bereichs oder Dauer nicht zwischen 1 und 72 Stunden.");
        if(filament.empty()||filament.size()>32||filament.find_first_not_of("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 -_")!=std::string::npos)
          throw std::runtime_error("Ungültiger Materialname für die Trocknung.");
        body.update({{"mode",1},{"zone_id",0},{"filament",filament},{"temp",temperature},{"duration",hours},{"cooling_temp",35}});
    }
    return body;
}
}
