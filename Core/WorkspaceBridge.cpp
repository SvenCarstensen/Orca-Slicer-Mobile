#include "BambuBridge.h"
#include "libslic3r/pchheader.hpp"
#include "libslic3r/Model.hpp"
#include "libslic3r/TriangleMeshSlicer.hpp"
#include "libslic3r/MeshBoolean.hpp"
#include "libslic3r/Preset.hpp"
#include "libslic3r/Utils.hpp"
#include "libslic3r/PrintConfig.hpp"
#include "libslic3r/Format/STL.hpp"
#include "libslic3r/Format/svg.hpp"
#include "libslic3r/Format/STEP.hpp"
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

void bs_apply_layer_ranges(ModelObject& object,const json& ranges) {
    if(!ranges.is_array()||ranges.size()>100)throw std::runtime_error("Ungültige Schichthöhenbereiche.");
    double last=0;
    for(const auto& row:ranges) {
        if(!row.is_array()||row.size()!=3)throw std::runtime_error("Ungültiger Schichthöhenbereich.");
        double lo=row[0],hi=row[1],height=row[2];
        if(!std::isfinite(lo)||!std::isfinite(hi)||!std::isfinite(height)||lo<last||hi<=lo||height<.01||height>1)throw std::runtime_error("Schichthöhenbereiche müssen aufsteigend, überlappungsfrei und positiv sein.");
        object.layer_config_ranges[{lo,hi}].set_key_value("layer_height",new ConfigOptionFloat(height));last=hi;
    }
}

// Equivalent to the desktop nozzle inventory's preset defaults, including racks.
void bs_init_printer_config(DynamicPrintConfig& config) {
    config.set_num_filaments(config.option<ConfigOptionFloats>("filament_diameter")->values.size());
    const size_t filamentCount=config.option<ConfigOptionFloats>("filament_diameter")->values.size();
    for(const char* key:{"filament_map","filament_map_2","filament_volume_map","filament_nozzle_map"}) {
        auto* map=config.option<ConfigOptionInts>(key,true);
        map->values.resize(filamentCount,map->values.empty()?1:map->values.front());
    }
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
    return {{"fields",fields},{"values",config_values(config)},{"filamentKeys",Preset::filament_options()}};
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
    auto extension=std::filesystem::path(source).extension().string();std::transform(extension.begin(),extension.end(),extension.begin(),::tolower);
    if(extension==".3mf") {
        auto tablet=read_tablet_project(source,directory);if(!tablet.is_null()) return tablet;
    }
    DynamicPrintConfig config;
    ConfigSubstitutionContext substitutions(ForwardCompatibilitySubstitutionRule::EnableSilent);
    struct ImportResources {
        PlateDataPtrs plates;std::vector<Preset*> presets;
        ~ImportResources() {for(auto* p:plates)delete p;for(auto* p:presets)delete p;}
    } resources;
    auto& plates=resources.plates;
    Model model;
    if(extension==".svg") {std::string message;if(!load_svg(source.c_str(),&model,message))throw std::runtime_error("SVG: "+message);model.add_default_instances();}
    else if(extension==".step"||extension==".stp") {bool cancelled=false;Step reader(source);if(reader.load()!=Step::Step_Status::LOAD_SUCCESS || reader.mesh(&model,cancelled,false,.03,.5)!=Step::Step_Status::MESH_SUCCESS)throw std::runtime_error("STEP konnte nicht gelesen werden.");model.add_default_instances();}
    else if(extension==".3mf") {En3mfType type=En3mfType::From_Other;Semver version;model=Model::read_from_archive(source,&config,&substitutions,type,LoadStrategy::AddDefaultInstances|LoadStrategy::LoadModel|LoadStrategy::LoadConfig,&plates,&resources.presets,&version);}
    else model=Model::read_from_file(source, &config, &substitutions, LoadStrategy::AddDefaultInstances | LoadStrategy::LoadModel | LoadStrategy::LoadConfig, &plates);
    json objects=json::array(); size_t total=0;
    for (size_t i=0;i<model.objects.size();++i) {
        auto* object=model.objects[i];
        auto mesh=object->mesh();
        total+=mesh.its.indices.size();
        if (total>600000) throw std::runtime_error("The project exceeds 600,000 triangles; simplify it before importing.");
        auto box=mesh.bounding_box();
        auto file=directory+"/object-"+std::to_string(i)+".stl";
        if (!store_stl(file.c_str(), &mesh, true)) throw std::runtime_error("Could not convert model");
        json ranges=json::array();
        for(const auto& [range,settings]:object->layer_config_ranges) if(auto* height=settings.get().option<ConfigOptionFloat>("layer_height")) ranges.push_back({range.first,range.second,height->value});
        objects.push_back({{"layerRanges",ranges},{"name",object->name},{"path",file},{"center",{box.center().x(),box.center().y(),box.min.z()}},
            {"settings",config_values(object->config.get())},{"volumes",object->volumes.size()}});
    }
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
            if(item.contains("layerRanges"))bs_apply_layer_ranges(*copy,item["layerRanges"]);
            if(item.contains("settings")) for(auto it=item["settings"].begin();it!=item["settings"].end();++it)
                copy->config.set_key_value(it.key(), [&] { DynamicPrintConfig c; c.set_deserialize_strict(it.key(),it.value().get<std::string>()); return c.option(it.key())->clone(); }());
            copy->config.set_key_value("extruder",new ConfigOptionInt(item.value("filament",1)));
        }
    }
    auto config=load_config(request.value("profile",""));
    if(request.contains("settings")) for(auto it=request["settings"].begin();it!=request["settings"].end();++it)
        config.set_deserialize_strict(it.key(),it.value().get<std::string>());
    auto path=request.at("path").get<std::string>();
    auto temporary=path+".partial.3mf";
    try {
        PlateData plate;plate.plate_index=0;plate.config.apply(config);
        for(size_t i=0;i<model.objects.size();++i)plate.objects_and_instances.emplace_back(int(i),0);
        StoreParams params;params.path=temporary.c_str();params.model=&model;params.config=&config;params.plate_data_list={&plate};
        params.strategy=SaveStrategy::Zip64|SaveStrategy::Silence;
        if(!store_bbs_3mf(params)) throw std::runtime_error("Could not save Bambu 3MF project");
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

extern std::string bs_text_svg(const std::string&,double);
static json geometry(const json& r) {
    const std::string action=r.at("action"),dir=r.at("directory");
    std::filesystem::create_directories(dir);
    std::vector<TriangleMesh> meshes;
    if(action=="cube" || action=="sphere" || action=="cylinder" || action=="text") {
        double size=r.value("size",20.),height=r.value("height",20.);
        if(!std::isfinite(size)||!std::isfinite(height)||size<.1||size>1000||height<.1||height>1000)throw std::runtime_error("Ungültige Abmessungen");
        if(action=="cube")meshes.push_back(TriangleMesh(its_make_cube(size,size,height)));
        if(action=="sphere")meshes.push_back(TriangleMesh(its_make_sphere(size/2,2*PI/90)));
        if(action=="cylinder")meshes.push_back(TriangleMesh(its_make_cylinder(size/2,height,2*PI/90)));
        if(action=="text") {
            auto text=r.at("text").get<std::string>();
            if(text.empty()||text.size()>500)throw std::runtime_error("Text muss 1 bis 500 Bytes lang sein.");
            auto svg=dir+"/text.svg";{std::ofstream f(svg);f<<bs_text_svg(text,size);}
            Model model;std::string message;if(!load_svg(svg.c_str(),&model,message))throw std::runtime_error("Textkontur: "+message);model.add_default_instances();TriangleMesh mesh=model.mesh();
            auto box=mesh.bounding_box();if(mesh.empty()||box.size().z()<=0)throw std::runtime_error("Schrift enthält keine extrudierbare Kontur.");
            mesh.scale(Vec3f(1,1,height/box.size().z()));meshes.push_back(std::move(mesh));
        }
    } else {
        auto model=Model::read_from_file(r.at("path").get<std::string>());
        TriangleMesh mesh=model.mesh();
        if(action=="split")meshes=mesh.split();
        else if(action=="cut") {
            float z=r.at("z");auto box=mesh.bounding_box();
            if(!std::isfinite(z)||z<=box.min.z()||z>=box.max.z())throw std::runtime_error("Schnittebene muss innerhalb des Objekts liegen.");
            indexed_triangle_set upper,lower;cut_mesh(mesh.its,z,&upper,&lower,true);
            meshes.emplace_back(std::move(lower));meshes.emplace_back(std::move(upper));
        } else if(action=="union"||action=="difference"||action=="intersection") {
            auto other=Model::read_from_file(r.at("other").get<std::string>());auto b=other.mesh();
            if(mesh.its.indices.size()+b.its.indices.size()>300000)throw std::runtime_error("Boolesche Operationen sind auf 300.000 Dreiecke begrenzt.");
            MeshBoolean::make_boolean(mesh,b,meshes,action=="union"?"UNION":action=="difference"?"A_NOT_B":"INTERSECTION");
        } else throw std::runtime_error("Unknown geometry operation");
    }
    json result=json::array();size_t count=0;
    for(auto& mesh:meshes) {
        if(mesh.empty())continue;
        count+=mesh.its.indices.size();if(count>600000)throw std::runtime_error("Ergebnis überschreitet 600.000 Dreiecke.");
        auto box=mesh.bounding_box();std::string path=dir+"/result-"+std::to_string(result.size())+".stl";
        if(!store_stl(path.c_str(),&mesh,true))throw std::runtime_error("Geometrie konnte nicht gespeichert werden.");
        result.push_back({{"path",path},{"center",{box.center().x(),box.center().y(),box.min.z()}},{"triangles",mesh.its.indices.size()},{"volume",mesh.volume()}});
    }
    if(result.empty())throw std::runtime_error("Die Operation ergibt keine druckbare Geometrie.");
    return {{"objects",result}};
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
        else if(operation=="geometry") value=geometry(request);
        else throw std::runtime_error("Unknown workspace operation");
        response=json({{"result",value}}).dump();
    } catch(const std::exception& e) {response=json({{"error",e.what()}}).dump();}
      catch(...) {response=json({{"error","Native workspace operation failed"}}).dump();}
    return response.c_str();
}
