#include "BambuBridge.h"
#include "libslic3r/pchheader.hpp"
#include "libslic3r/Model.hpp"
#include "libslic3r/Utils.hpp"
#include "libslic3r/PrintConfig.hpp"
#include "libslic3r/Format/STL.hpp"
#include "libslic3r/Format/3mf.hpp"
#include "libslic3r/Format/bbs_3mf.hpp"
#include "libslic3r/GCode/GCodeProcessor.hpp"
#include <nlohmann/json.hpp>
#include <miniz.h>
#include <fstream>
#include <filesystem>
#include <mutex>
using namespace Slic3r;
using json = nlohmann::json;
std::mutex bs_engine_mutex;

// Equivalent to the desktop nozzle inventory's preset defaults, including racks.
void bs_init_printer_config(DynamicPrintConfig& config) {
    auto diameters=config.option<ConfigOptionFloats>("nozzle_diameter")->values;
    auto maximum=config.option<ConfigOptionInts>("extruder_max_nozzle_count")->values;
    std::vector<int> counts, slots, types; std::vector<double> nozzleDiameters;
    int slotId=0;
    for(size_t e=0;e<diameters.size();++e) {
        int count=e<maximum.size() ? std::max(1,maximum[e]) : 1;
        counts.push_back(count);
        for(int s=0;s<count;++s) {
            slots.push_back(slotId++);nozzleDiameters.push_back(diameters[e]);
            types.push_back(int(get_default_nozzle_volume_type(config,int(e),s)));
        }
    }
    config.option<ConfigOptionInts>("extruder_nozzle_count",true)->values=counts;
    config.option<ConfigOptionInts>("extruder_nozzle_slot",true)->values=slots;
    config.option<ConfigOptionFloats>("extruder_nozzle_diameter",true)->values=nozzleDiameters;
    config.option<ConfigOptionEnumsGeneric>("extruder_nozzle_volume_type",true)->values=types;
}

static DynamicPrintConfig load_config(const std::string& path) {
    DynamicPrintConfig config;
    config.apply(FullPrintConfig::defaults());
    if (!path.empty()) {
        ConfigSubstitutionContext substitutions(ForwardCompatibilitySubstitutionRule::EnableSilent);
        std::map<std::string,std::string> attributes; std::string reason;
        if (config.load_from_json(path, substitutions, false, attributes, reason) != 0)
            throw std::runtime_error("Cannot load profile: " + reason);
    }
    bs_init_printer_config(config);
    return config;
}
static json config_values(const DynamicPrintConfig& config) {
    json values = json::object();
    for (const auto& key : config.keys()) values[key] = config.option(key)->serialize();
    return values;
}
static json schema(const json& request) {
    auto config = load_config(request.value("profile", ""));
    json fields = json::array();
    for (const auto& key : config.keys()) {
        auto* def = print_config_def.get(key);
        if (!def || def->label.empty()) continue;
        fields.push_back({{"key",key},{"label",def->full_label.empty() ? def->label : def->full_label},{"category",def->category},
            {"tooltip",def->tooltip},{"unit",def->sidetext},{"type",int(def->type)},
            {"mode",int(def->mode)},{"readonly",def->readonly || key == "post_process"},
            {"multiline",def->multiline},{"enumValues",def->enum_values},{"enumLabels",def->enum_labels},
            {"min",def->min == ConfigOptionDef::min_default ? json(nullptr) : json(def->min)},
            {"max",def->max == ConfigOptionDef::max_default ? json(nullptr) : json(def->max)},
            {"value",config.option(key)->serialize()}});
    }
    return {{"fields",fields},{"values",config_values(config)}};
}
// Keep the editable tablet scene inside the 3MF ZIP. The standard model remains
// readable by desktop slicers; this extension preserves local meshes and plates.
struct ProjectZip {
    mz_zip_archive archive{};
    bool open=false;
    explicit ProjectZip(const std::string& path) {open=mz_zip_reader_init_file(&archive,path.c_str(),0);}
    ~ProjectZip() {if(open) mz_zip_reader_end(&archive);}
    std::string read(const std::string& name, size_t limit, bool optional=false) {
        int index=open ? mz_zip_reader_locate_file(&archive,name.c_str(),nullptr,0) : -1;
        if(index<0 && optional) return {};
        mz_zip_archive_file_stat stat{};
        if(index<0 || !mz_zip_reader_file_stat(&archive,index,&stat) || stat.m_uncomp_size>limit)
            throw std::runtime_error("Missing or oversized tablet project asset");
        size_t size=0;
        void* data=mz_zip_reader_extract_file_to_heap(&archive,name.c_str(),&size,0);
        if(!data) throw std::runtime_error("Damaged tablet project asset");
        std::string result(static_cast<char*>(data),size);mz_free(data);return result;
    }
};
static json read_tablet_project(const std::string& source,const std::string& directory) {
    ProjectZip zip(source);
    auto text=zip.read("Metadata/ipad-studio.json",2*1024*1024,true);
    if(text.empty()) return nullptr;
    auto state=json::parse(text);
    if(state.value("version",0)!=1) throw std::runtime_error("Unsupported tablet project version");
    json objects=json::array();size_t total=0;
    for(size_t i=0;i<state.at("objects").size();++i) {
        auto bytes=zip.read("Metadata/ipad-object-"+std::to_string(i)+".stl",30000084);
        total+=bytes.size();
        if(total>100*1024*1024) throw std::runtime_error("Tablet project exceeds 100 MB");
        auto file=directory+"/object-"+std::to_string(i)+".stl";
        std::ofstream out(file,std::ios::binary);out.write(bytes.data(),bytes.size());
        if(!out) throw std::runtime_error("Could not unpack tablet project");
        auto item=state["objects"][i];item["path"]=file;objects.push_back(item);
    }
    return {{"tablet",state},{"objects",objects}};
}
static void append_project_asset(const std::string& path,const std::string& name,const std::string& bytes) {
    if(!mz_zip_add_mem_to_archive_file_in_place(path.c_str(),name.c_str(),bytes.data(),bytes.size(),nullptr,0,MZ_DEFAULT_COMPRESSION))
        throw std::runtime_error("Could not save tablet project metadata");
}

static json import_model(const json& request) {
    std::string source=request.at("path"), directory=request.at("directory");
    std::filesystem::create_directories(directory);
    if(std::filesystem::path(source).extension()==".3mf") {
        auto tablet=read_tablet_project(source,directory);if(!tablet.is_null()) return tablet;
    }
    DynamicPrintConfig config;
    ConfigSubstitutionContext substitutions(ForwardCompatibilitySubstitutionRule::EnableSilent);
    PlateDataPtrs plates;
    Model model = Model::read_from_file(source, &config, &substitutions, LoadStrategy::AddDefaultInstances | LoadStrategy::LoadModel | LoadStrategy::LoadConfig, &plates);
    json objects=json::array(); size_t total=0;
    for (size_t i=0;i<model.objects.size();++i) {
        auto* object=model.objects[i];
        auto mesh=object->mesh();
        total+=mesh.its.indices.size();
        if (total>600000) throw std::runtime_error("The project exceeds 600,000 triangles; simplify it before importing.");
        auto box=mesh.bounding_box();
        auto file=directory+"/object-"+std::to_string(i)+".stl";
        if (!store_stl(file.c_str(), &mesh, true)) throw std::runtime_error("Could not convert model");
        objects.push_back({{"name",object->name},{"path",file},{"center",{box.center().x(),box.center().y(),box.min.z()}},
            {"settings",config_values(object->config.get())},{"volumes",object->volumes.size()}});
    }
    for (auto* p:plates) delete p;
    return {{"objects",objects},{"settings",config_values(config)},
      {"notice","Desktop-3MF als Geometrie und Einstellungen importiert. Bemalungen, Modifikatoren und eingebettete Projektdateien werden noch nicht übernommen; die Originaldatei bleibt unverändert."}};
}
static json write_project(const json& request) {
    Model model;
    for (const auto& item:request.at("objects")) {
        auto loaded=Model::read_from_file(item.at("path").get<std::string>());
        for (auto* object:loaded.objects) {
            auto* copy=model.add_object(*object);
            copy->name=item.value("name",object->name);
            if(item.contains("settings")) for(auto it=item["settings"].begin();it!=item["settings"].end();++it)
                copy->config.set_key_value(it.key(), [&] { DynamicPrintConfig c; c.set_deserialize_strict(it.key(),it.value().get<std::string>()); return c.option(it.key())->clone(); }());
        }
    }
    auto config=load_config(request.value("profile",""));
    if(request.contains("settings")) for(auto it=request["settings"].begin();it!=request["settings"].end();++it)
        config.set_deserialize_strict(it.key(),it.value().get<std::string>());
    auto path=request.at("path").get<std::string>();
    auto temporary=path+".partial.3mf";
    try {
        if(!store_3mf(temporary.c_str(),&model,&config,false)) throw std::runtime_error("Could not save 3MF project");
        if(request.contains("tablet")) {
            append_project_asset(temporary,"Metadata/ipad-studio.json",request["tablet"].dump());
            size_t i=0;
            for(const auto& item:request.at("objects")) {
                std::ifstream in(item.at("localPath").get<std::string>(),std::ios::binary);
                if(!in) throw std::runtime_error("Cannot read local project mesh");
                std::string bytes((std::istreambuf_iterator<char>(in)),std::istreambuf_iterator<char>());
                append_project_asset(temporary,"Metadata/ipad-object-"+std::to_string(i++)+".stl",bytes);
            }
        }
        std::filesystem::rename(temporary,path);
    } catch(...) {std::filesystem::remove(temporary);throw;}
    return {{"path",path}};
}
static json preview(const json& request) {
    GCodeProcessor processor;
    processor.process_file(request.at("path").get<std::string>());
    const auto& result=processor.get_result();
    std::map<int,json> layers;
    Vec3f previous=Vec3f::Zero(); size_t segments=0;
    for (const auto& move:result.moves) {
        const bool extrusion=move.type==EMoveType::Extrude;
        const bool travel=move.type==EMoveType::Travel;
        const float z=move.print_z > 0 ? move.print_z : move.position.z();
        if((extrusion||travel) && z>0) {
            int layer=int(std::round(z*10000));
            if (!layers.count(layer)) layers[layer]=json::array();
            auto append=[&](const Vec3f& p) {
                if(++segments>3000000) throw std::runtime_error("Toolpath preview exceeds three million segments.");
                layers[layer].push_back({previous.x(),previous.y(),previous.z(),p.x(),p.y(),p.z(),move.width,
                    extrusion ? int(move.extrusion_role) : -1,int(move.extruder_id),move.feedrate});
                previous=p;
            };
            // Linear moves may retain the parser's preceding arc buffer.
            if(move.is_arc_move_with_interpolation_points())
                for(const auto& p:move.interpolation_points) append(p);
            append(move.position);
        }
        previous=move.position;
    }
    json outputLayers=json::array();
    for (const auto& pair:layers) outputLayers.push_back({{"z",pair.first/10000.},{"segments",pair.second}});
    json output={{"layers",outputLayers},{"seconds",result.print_statistics.modes[0].time},{"segments",segments}};
    std::string out=request.at("output");
    std::ofstream file(out); file<<output.dump();
    if(!file) throw std::runtime_error("Could not write toolpath preview");
    return {{"path",out},{"layers",layers.size()},{"seconds",result.print_statistics.modes[0].time},{"segments",segments}};
}
const char* bs_workspace(const char* input) {
    static thread_local std::string response;
    try {
        std::lock_guard<std::mutex> lock(bs_engine_mutex);
        set_temporary_dir(std::filesystem::temp_directory_path().string());
        auto request=json::parse(input); auto operation=request.at("operation");
        json value;
        if(operation=="schema") value=schema(request);
        else if(operation=="import") value=import_model(request);
        else if(operation=="project") value=write_project(request);
        else if(operation=="preview") value=preview(request);
        else throw std::runtime_error("Unknown workspace operation");
        response=json({{"result",value}}).dump();
    } catch(const std::exception& e) {response=json({{"error",e.what()}}).dump();}
      catch(...) {response=json({{"error","Native workspace operation failed"}}).dump();}
    return response.c_str();
}
