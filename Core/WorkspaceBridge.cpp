#include "BambuBridge.h"
#include "ModelEditing.hpp"
#include "libslic3r/pchheader.hpp"
#include "libslic3r/Model.hpp"
#include "libslic3r/Orient.hpp"
#include "libslic3r/Geometry.hpp"
#include "libslic3r/TriangleMeshSlicer.hpp"
#include "libslic3r/CutUtils.hpp"
#include "libslic3r/MeshBoolean.hpp"
#include "libslic3r/Preset.hpp"
#include "libslic3r/Utils.hpp"
#include "libslic3r/PrintConfig.hpp"
#include "libslic3r/Print.hpp"
#include "libslic3r/Slicing.hpp"
#include "libslic3r/QuadricEdgeCollapse.hpp"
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
#include <tbb/global_control.h>
#include <tbb/task_arena.h>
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

void bs_apply_layer_profile(ModelObject& object,const json& input) {
    auto profile=input.get<std::vector<double>>();
    if(profile.size()%2 || profile.size()>200000)throw std::runtime_error("Ungültiges Schichthöhenprofil.");
    double previous=-1;
    for(size_t i=0;i<profile.size();i+=2) {
        if(!std::isfinite(profile[i]) || !std::isfinite(profile[i+1]) || profile[i]<0 || profile[i]<previous || profile[i+1]<.01 || profile[i+1]>1)
            throw std::runtime_error("Ungültiges Schichthöhenprofil.");
        previous=profile[i];
    }
    object.layer_height_profile.set(std::move(profile));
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
    return {{"fields",fields},{"values",config_values(config)},{"filamentKeys",Preset::filament_options()},{"processKeys",Preset::print_options()}};
}

// Use the original typed configuration to capture exactly one user preset.
// The JSON representation is the same one used by the bundled preset catalog.
static json capture_preset(const json& r) {
    auto config=load_config(r.at("profile"));
    for(auto it=r.at("settings").begin();it!=r.at("settings").end();++it)
        if(it.key()!="post_process")config.set_deserialize_strict(it.key(),it.value().get<std::string>());
    bool filament=r.value("filament",false);int slot=r.value("slot",0);
    auto count=config.option<ConfigOptionFloats>("filament_diameter")->values.size();
    if(slot<0 || size_t(slot)>=count)throw std::runtime_error("Ungültiger Filamentslot.");
    json values=json::object();
    for(const auto& key:r.value("all",false)?config.keys():(filament?Preset::filament_options():Preset::print_options())) {
        auto* option=config.option(key);if(!option || key=="post_process")continue;
        if(auto* vector=dynamic_cast<const ConfigOptionVectorBase*>(option)) {
            auto parts=vector->vserialize();
            if(filament && !r.value("all",false) && !parts.empty())values[key]=json::array({parts[std::min(size_t(slot),parts.size()-1)]});
            else values[key]=parts;
        } else if(auto* text=dynamic_cast<const ConfigOptionString*>(option))values[key]=text->value;
        else values[key]=option->serialize();
    }
    return {{"config",values}};
}

static json adaptive_layers(const json& r) {
    auto model=Model::read_from_file(r.at("path").get<std::string>());
    if(model.objects.size()!=1)throw std::runtime_error("Ein einzelnes Modell wird benötigt.");
    auto& object=*model.objects.front();
    auto config=load_config(r.at("profile"));
    for(auto it=r.at("settings").begin();it!=r.at("settings").end();++it)
        config.set_deserialize_strict(it.key(),it.value().get<std::string>());
    for(auto it=r.at("objectSettings").begin();it!=r.at("objectSettings").end();++it)
        object.config.set_key_value(it.key(), [&] { DynamicPrintConfig c; c.set_deserialize_strict(it.key(),it.value().get<std::string>()); return c.option(it.key())->clone(); }());
    object.config.set_key_value("extruder",new ConfigOptionInt(r.value("filament",1)));
    const auto box=object.raw_mesh_bounding_box();
    const double height=box.size().z();
    if(height<=0 || height>2000 || object.mesh().its.indices.size()>600000)throw std::runtime_error("Ungültiges Modell für adaptive Schichten.");
    object.translate(Vec3d(0,0,-box.min.z()));
    auto params=PrintObject::slicing_parameters(config,object,float(height));
    float quality=r.value("quality",.5f);
    if(!std::isfinite(quality)||quality<0||quality>1)throw std::runtime_error("Qualität muss zwischen 0 und 1 liegen.");
    auto profile=layer_height_profile_adaptive(params,object,quality);
    const int radius=r.value("smooth",0);
    if(radius<0||radius>10)throw std::runtime_error("Ungültige Glättung.");
    if(radius)profile=smooth_height_profile(profile,params,HeightProfileSmoothingParams(radius,true));
    return {{"profile",profile},{"min",params.min_layer_height},{"max",params.max_layer_height}};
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
    auto text=zip.read("Metadata/ipad-studio.json",32*1024*1024,true);
    if(text.empty()) return nullptr;
    auto state=json::parse(text);
    if(state.value("version",0)!=1 && state.value("version",0)!=2) throw std::runtime_error("Unsupported tablet project version");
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
    if(extension==".3mf" && !request.value("ignoreTablet",false)) {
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
        json volumeDetails=json::array();
        for(const auto* v:object->volumes)volumeDetails.push_back({
          {"type",int(v->type())},{"materialPaint",!v->mmu_segmentation_facets.empty()},
          {"supportPaint",!v->supported_facets.empty()},{"seamPaint",!v->seam_facets.empty()},
          {"fuzzyPaint",!v->fuzzy_skin_facets.empty()}});
        objects.push_back({{"volumeDetails",volumeDetails},{"layerRanges",ranges},{"name",object->name},{"path",file},{"center",{box.center().x(),box.center().y(),box.min.z()}},
            {"settings",config_values(object->config.get())},{"volumes",object->volumes.size()}});
    }
    return {{"objects",objects},{"settings",config_values(config)},
      {"notice","Desktop-3MF als Geometrie und Einstellungen importiert. Bemalungen, Modifikatoren und eingebettete Projektdateien werden noch nicht übernommen; die Originaldatei bleibt unverändert."}};
}
static json write_project(const json& request) {
    Model model;
    std::map<std::string,ModelObject*> roots;
    for(int pass=0;pass<2;++pass) for (const auto& item:request.at("objects")) {
        if(item.contains("parentId") != bool(pass))continue;
        auto loaded=Model::read_from_file(item.at("path").get<std::string>());
        bs_add_scene_volume(model,loaded.mesh(),item,roots);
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
static json orient_object(const json& r) {
    auto model = Model::read_from_file(r.at("path").get<std::string>());
    orientation::OrientMesh item;
    item.mesh = model.mesh();
    const auto box = item.mesh.bounding_box();
    if(item.mesh.its.indices.size() < 4 || item.mesh.its.indices.size() > 600000 ||
       item.mesh.empty() || !box.min.allFinite() || !box.max.allFinite() ||
       box.size().minCoeff() < 0.000001 || std::abs(item.mesh.volume()) < 0.000001)
        throw std::runtime_error("Automatisches Ausrichten benötigt ein räumliches Modell mit Volumen.");
    for(const auto& v : item.mesh.its.vertices)
        if(!v.allFinite()) throw std::runtime_error("Ungültige Modellkoordinaten.");
    auto config = load_config(r.value("profile", ""));
    if(r.contains("settings")) for(auto it=r["settings"].begin();it!=r["settings"].end();++it)
        config.set_deserialize_strict(it.key(),it.value().get<std::string>());
    item.overhang_angle = r.value("overhangAngle", double(config.opt_int("support_threshold_angle")));
    if(!std::isfinite(item.overhang_angle) || item.overhang_angle < 0 || item.overhang_angle > 90)
        throw std::runtime_error("Ungültiger Überhangwinkel.");
    const auto fan = config.option<ConfigOptionEnum<FanDirection>>("fan_direction");
    if(fan && fan->value != FanDirection::fdUndefine && config.opt_bool("auxiliary_fan")) {
        item.has_cooling_fan = true;
        item.cooling_direction = fan->value == FanDirection::fdRight ? Vec3d(1,0,0) : Vec3d(-1,0,0);
    }
    // Match the desktop's default "minimize support area" preset, without its
    // memcpy between types containing std::function members.
    const orientation::OrientParamsArea area;
    orientation::OrientParams params;
    params.TAR_A=area.TAR_A; params.TAR_B=area.TAR_B; params.RELATIVE_F=area.RELATIVE_F;
    params.CONTOUR_F=area.CONTOUR_F; params.BOTTOM_F=area.BOTTOM_F; params.BOTTOM_HULL_F=area.BOTTOM_HULL_F;
    params.TAR_C=area.TAR_C; params.TAR_D=area.TAR_D; params.TAR_E=area.TAR_E;
    params.FIRST_LAY_H=area.FIRST_LAY_H; params.VECTOR_TOL=area.VECTOR_TOL; params.NEGL_FACE_SIZE=area.NEGL_FACE_SIZE;
    params.ASCENT=area.ASCENT; params.PLAFOND_ADV=area.PLAFOND_ADV; params.CONTOUR_AMOUNT=area.CONTOUR_AMOUNT;
    params.OV_H=area.OV_H; params.height_offset=area.height_offset; params.height_log=area.height_log;
    params.height_log_k=area.height_log_k; params.LAF_MAX=area.LAF_MAX; params.LAF_MIN=area.LAF_MIN;
    params.TAR_LAF=area.TAR_LAF; params.TAR_PROJ_AREA=area.TAR_PROJ_AREA;
    params.BOTTOM_MIN=area.BOTTOM_MIN; params.BOTTOM_MAX=area.BOTTOM_MAX;
    params.height_to_bottom_hull_ratio_MIN=area.height_to_bottom_hull_ratio_MIN;
    params.BOTTOM_HULL_MAX=area.BOTTOM_HULL_MAX; params.APPERANCE_FACE_SUPP=area.APPERANCE_FACE_SUPP;
    params.min_volume=false; params.parallel=true;
    params.progressind=[](unsigned, std::string) {};
    params.stopcondition=[] { return false; };
    orientation::OrientMeshs items; items.emplace_back(std::move(item));
    tbb::global_control threads(tbb::global_control::max_allowed_parallelism, 4);
    tbb::task_arena arena(4);
    arena.execute([&] { orientation::orient(items, {}, params); });
    const auto angles = r.at("rotation").get<std::vector<double>>();
    if(angles.size()!=3 || !std::all_of(angles.begin(),angles.end(),[](double a) { return std::isfinite(a); }))
        throw std::runtime_error("Ungültige Objektdrehung.");
    const Matrix3d previous = Geometry::rotation_transform(Vec3d(angles[0],angles[1],angles[2]) * (PI/180.)).linear();
    const Matrix3d combined = items[0].rotation_matrix_vertical * items[0].rotation_matrix * previous;
    if(!combined.allFinite() || std::abs(combined.determinant()-1.) > 0.0001)
        throw std::runtime_error("Keine gültige Ausrichtung gefunden.");
    const Vec3d rotation = Geometry::extract_euler_angles(combined) * (180./PI);
    return {{"rotation", {rotation.x(),rotation.y(),rotation.z()}}};
}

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
        if(action=="simplify") {
            const auto target=r.at("triangles").get<int>();
            if(target<4 || target>=int(mesh.its.indices.size()))throw std::runtime_error("Die Zielanzahl muss zwischen 4 und der bisherigen Dreiecksanzahl liegen.");
            its_quadric_edge_collapse(mesh.its,uint32_t(target));
            meshes.push_back(std::move(mesh));
        }
        else if(action=="split")meshes=mesh.split();
        else if(action=="cut") {
            const auto original=mesh.bounding_box();
            Vec3d origin(0,0,r.value("z",original.center().z())),normal(0,0,1);
            if(r.contains("normal")) {
                const auto n=r.at("normal").get<std::vector<double>>(),o=r.at("origin").get<std::vector<double>>();
                if(n.size()!=3||o.size()!=3)throw std::runtime_error("Ungültige Schnittebene.");
                normal=Vec3d(n[0],n[1],n[2]);origin=Vec3d(o[0],o[1],o[2]);
            }
            if(!origin.allFinite()||!normal.allFinite()||normal.norm()<.00001)throw std::runtime_error("Ungültige Schnittebene.");
            normal.normalize();
            Transform3d plane=Transform3d::Identity();
            plane.linear()=Eigen::Quaterniond::FromTwoVectors(normal,Vec3d::UnitZ()).toRotationMatrix();
            if(r.contains("planeXAxis")) {
                const auto a=r.at("planeXAxis").get<std::vector<double>>();
                if(a.size()!=3)throw std::runtime_error("Ungültige Verbinderachsen.");
                Vec3d u(a[0],a[1],a[2]);
                if(!u.allFinite()||u.norm()<.00001||std::abs(u.normalized().dot(normal))>.00001)
                    throw std::runtime_error("Verbinderachse muss auf der Schnittebene liegen.");
                u.normalize();plane.linear().row(0)=u.transpose();
                plane.linear().row(1)=normal.cross(u).transpose();plane.linear().row(2)=normal.transpose();
            }
            plane.translation()=-plane.linear()*origin;
            mesh.transform(plane);
            auto box=mesh.bounding_box();
            if(box.min.z()>=-.00001||box.max.z()<=.00001)throw std::runtime_error("Schnittebene muss innerhalb des Objekts liegen.");
            const bool keepLower=r.value("keepLower",true),keepUpper=r.value("keepUpper",true),layFlat=r.value("layFlat",false);
            if(!keepLower&&!keepUpper)throw std::runtime_error("Mindestens eine Schnitthälfte behalten.");
            const std::string connector=r.value("connectorType",r.value("connectorDiameter",0.)!=0?std::string("dowel"):std::string("none"));
            if(connector!="none" && connector!="dowel" && connector!="dovetail")throw std::runtime_error("Unbekannter Verbindertyp.");
            std::vector<TriangleMesh> halves;
            if(connector=="dovetail") {
                const double width=r.value("dovetailWidth",8.),height=r.value("dovetailDepth",4.),angle=r.value("dovetailAngle",60.);
                const double direction=r.value("dovetailDirection",0.),widthGap=r.value("connectorClearance",.2),depthGap=r.value("dovetailDepthClearance",.2);
                const double x=r.value("dovetailX",0.),y=r.value("dovetailY",0.);
                if(!std::isfinite(width)||!std::isfinite(height)||!std::isfinite(angle)||!std::isfinite(direction)||!std::isfinite(widthGap)||!std::isfinite(depthGap)||!std::isfinite(x)||!std::isfinite(y) ||
                   width<2||width>100||height<1||height>30||angle<30||angle>80||std::abs(direction)>360||widthGap<0||widthGap>1||depthGap<0||depthGap>1||widthGap>=width*.25||depthGap>=height*.25||!keepLower||!keepUpper)
                    throw std::runtime_error("Ungültiger Schwalbenschwanz: Breite 2–100 mm, Höhe 1–30 mm, Winkel 30–80°, Spiel bis 1 mm und unter einem Viertel der Abmessung; beide Hälften behalten.");
                if(mesh.its.indices.size()>300000)throw std::runtime_error("Schwalbenschwanzschnitt ist auf 300.000 Dreiecke begrenzt.");
                Transform3d axis=Transform3d::Identity();axis.linear()=Eigen::AngleAxisd(direction*PI/180,Vec3d::UnitZ()).toRotationMatrix();axis.translation()=Vec3d(x,y,0);
                auto local=mesh;local.transform(axis.inverse());const auto bounds=local.bounding_box();
                const double halfWide=width*.5+height/std::tan(angle*PI/180);
                if(bounds.min.z()>=-height*.5 || bounds.max.z()<=height*.5 || bounds.min.x()>=-halfWide || bounds.max.x()<=halfWide)
                    throw std::runtime_error("Schwalbenschwanz passt nicht vollständig in den Schnittbereich. Breite/Höhe reduzieren oder Position ändern.");
                Model source;auto* object=source.add_object("Dovetail","model.stl",local);object->add_instance();
                Cut cut(object,0,Transform3d::Identity(),ModelObjectCutAttribute::KeepUpper|ModelObjectCutAttribute::KeepLower);
                Groove groove;groove.width=width;groove.depth=height;groove.flaps_angle=angle*PI/180;groove.angle=0;
                groove.width_tolerance=widthGap;groove.depth_tolerance=depthGap;
                const auto& result=cut.perform_with_groove(groove,Transform3d::Identity());
                if(result.size()!=2)throw std::runtime_error("Schwalbenschwanz ergibt keine zwei verbundenen Schnitthälften.");
                // The native cut returns upper, lower. Keep the existing common placement order.
                halves.push_back(result[1]->mesh());halves.push_back(result[0]->mesh());
                // Upstream retains adjacent closed shells from its seven plane cuts.
                // Fuse their coincident internal faces before exporting standalone STL halves.
                for(auto& half:halves) {
                    // Repeated plane transforms can separate coincident caps by a few
                    // float ULPs. Weld at 0.00001 mm before the exact self-union.
                    for(auto& vertex:half.its.vertices)for(int axis=0;axis<3;++axis)
                        vertex[axis]=float(std::round(double(vertex[axis])*100000.)/100000.);
                    its_merge_vertices(half.its);its_remove_degenerate_faces(half.its);
                    MeshBoolean::self_union(half);
                    half.transform(axis);
                }
                if(halves[0].empty()||halves[1].empty()||halves[0].bounding_box().max.z()<height*.5-.01||halves[1].bounding_box().min.z()>-height*.5+depthGap+.01)
                    throw std::runtime_error("Schwalbenschwanz trifft keine tragende Geometrie in beiden Hälften.");
            } else {
                indexed_triangle_set upper,lower;cut_mesh(mesh.its,0,&upper,&lower,true);
                halves.emplace_back(std::move(lower));halves.emplace_back(std::move(upper));
            }
            const double diameter=r.value("connectorDiameter",0.),depth=r.value("connectorDepth",4.),clearance=r.value("connectorClearance",.2);
            std::vector<TriangleMesh> pins;
            if(connector=="dowel") {
                if(!std::isfinite(diameter)||!std::isfinite(depth)||!std::isfinite(clearance)||diameter<1||diameter>30||depth<1||depth>30||clearance<0||clearance>1||!keepLower||!keepUpper)
                    throw std::runtime_error("Ungültiger Steckverbinder. Beide Hälften müssen erhalten bleiben.");
                if(mesh.its.indices.size()>300000)throw std::runtime_error("Steckverbinder sind auf 300.000 Dreiecke begrenzt.");
                auto positions=r.value("connectorPositions",json::array({{0,0}}));
                if(!positions.is_array()||positions.empty()||positions.size()>16)throw std::runtime_error("1 bis 16 Verbinderpositionen verwenden.");
                for(size_t i=0;i<positions.size();++i)for(size_t j=0;j<i;++j) {
                    const auto a=positions[i].get<std::vector<double>>(),b=positions[j].get<std::vector<double>>();
                    if(a.size()!=2||b.size()!=2)throw std::runtime_error("Ungültige Verbinderposition.");
                    if(std::hypot(a[0]-b[0],a[1]-b[1])<=diameter+clearance+.0001)
                        throw std::runtime_error("Steckstifte dürfen sich nicht berühren oder überschneiden.");
                }
                for(const auto& row:positions) {
                    if(!row.is_array()||row.size()!=2)throw std::runtime_error("Ungültige Verbinderposition.");
                    const double x=row[0],y=row[1];if(!std::isfinite(x)||!std::isfinite(y))throw std::runtime_error("Ungültige Verbinderposition.");
                    TriangleMesh socket(its_make_cylinder((diameter+clearance)/2,depth*2,2*PI/48));socket.translate(Vec3f(x,y,-depth));
                    for(auto& half:halves) {
                        const double before=std::abs(half.volume());std::vector<TriangleMesh> pieces;
                        MeshBoolean::make_boolean(half,socket,pieces,"A_NOT_B");TriangleMesh joined;
                        for(auto& piece:pieces)joined.merge(piece);
                        if(joined.empty()||before-std::abs(joined.volume())<PI*std::pow((diameter+clearance)/2,2)*depth*.98)throw std::runtime_error("Verbinder liegt nicht ausreichend in beiden Schnitthälften.");
                        half=std::move(joined);
                    }
                    TriangleMesh pin(its_make_cylinder(diameter/2,depth*2-clearance,2*PI/48));
                    pin.translate(Vec3f(original.max.x()+diameter*(2+pins.size()*1.5),original.center().y(),0));pins.push_back(std::move(pin));
                }
            }
            for(size_t i=0;i<halves.size();++i) {
                if((i==0&&!keepLower)||(i==1&&!keepUpper))continue;
                if(layFlat) {
                    if(i==0)halves[i].rotate_x(PI);
                    auto b=halves[i].bounding_box();
                    halves[i].translate(Vec3f(original.center().x()-b.center().x(),original.center().y()-b.center().y(),-b.min.z()));
                } else halves[i].transform(plane.inverse());
                meshes.push_back(std::move(halves[i]));
            }
            for(auto& pin:pins)meshes.push_back(std::move(pin));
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
        else if(operation=="capture_preset") value=capture_preset(request);
        else if(operation=="adaptive_layers") value=adaptive_layers(request);
        else if(operation=="import") value=import_model(request);
        else if(operation=="project") value=write_project(request);
        else if(operation=="preview") value=preview(request);
        else if(operation=="geometry") value=geometry(request);
        else if(operation=="orient") value=orient_object(request);
        else throw std::runtime_error("Unknown workspace operation");
        response=json({{"result",value}}).dump();
    } catch(const std::exception& e) {response=json({{"error",e.what()}}).dump();}
      catch(...) {response=json({{"error","Native workspace operation failed"}}).dump();}
    return response.c_str();
}
