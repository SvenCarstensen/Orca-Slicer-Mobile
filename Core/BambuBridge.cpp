#include "BambuBridge.h"
#include "libslic3r/pchheader.hpp"
#include "libslic3r/Model.hpp"
#include "libslic3r/Print.hpp"
#include "libslic3r/PrintConfig.hpp"
#include "libslic3r/Utils.hpp"
#include <nlohmann/json.hpp>
#include <tbb/global_control.h>
#include <tbb/task_arena.h>
#include <atomic>
#include <algorithm>
#include <cmath>
#include <cstdio>
#include <fstream>
#include <mutex>

using namespace Slic3r;
struct BSJob {
    std::atomic<float> progress{0};
    std::atomic<bool> cancelled{false};
    Print print;
    std::string result, error;
};
const char* bs_engine_version() { return "Bambu Studio cf1945f · iPad port 0.1"; }
BSJob* bs_job_create() { try { return new BSJob; } catch (...) { return nullptr; } }
float bs_job_progress(const BSJob* j) { return j ? j->progress.load() : 0; }
void bs_job_cancel(BSJob* j) { if (j) { j->cancelled = true; j->print.cancel(); } }
const char* bs_job_result(const BSJob* j) { return j ? j->result.c_str() : ""; }
const char* bs_job_error(const BSJob* j) { return j ? j->error.c_str() : "Could not allocate slicing job"; }
void bs_job_destroy(BSJob* j) { delete j; }

int bs_job_run(BSJob* job, const float* triangles, size_t triangle_count,
               const char* profile_path, const char* options_json, const char* output_path) {
    if (!job) return 1;
    std::string temporary;
    try {
        if (!triangles || triangle_count == 0 || triangle_count > 1000000 || !profile_path || !output_path)
            throw std::runtime_error("Invalid model or output path");
        if (job->cancelled) throw CanceledException();
        // Avoid unbounded worker pools and simultaneous engine global-state mutations.
        static std::mutex engine_mutex;
        std::unique_lock<std::mutex> engine_lock(engine_mutex);
        if (job->cancelled) throw CanceledException();
        tbb::global_control threads(tbb::global_control::max_allowed_parallelism, 4);
        set_logging_level(1);
        indexed_triangle_set its;
        its.vertices.reserve(triangle_count * 3);
        its.indices.reserve(triangle_count);
        for (size_t t = 0; t < triangle_count; ++t) {
            for (size_t v = 0; v < 3; ++v) {
                const float* p = triangles + t * 9 + v * 3;
                if (!std::isfinite(p[0]) || !std::isfinite(p[1]) || !std::isfinite(p[2]))
                    throw std::runtime_error("Model contains non-finite coordinates");
                its.vertices.emplace_back(p[0], p[1], p[2]);
            }
            its.indices.emplace_back(int(t*3), int(t*3+1), int(t*3+2));
        }
        its_merge_vertices(its);
        TriangleMesh mesh(std::move(its));
        Model model;
        auto* object = model.add_object("iPad model", "model.stl", std::move(mesh));
        object->add_instance();
        object->config.set_key_value("extruder", new ConfigOptionInt(1));

        // apply() creates options through their definitions, retaining enum maps.
        // Cloning FullPrintConfig directly copies enum-vector defaults with null maps.
        DynamicPrintConfig config;
        config.apply(FullPrintConfig::defaults());
        std::map<std::string,std::string> attributes;
        std::string reason;
        ConfigSubstitutionContext substitutions(ForwardCompatibilitySubstitutionRule::EnableSilent);
        if (config.load_from_json(profile_path, substitutions, false, attributes, reason) != 0)
            throw std::runtime_error("Could not load printer profile: " + reason);
        const auto options = nlohmann::json::parse(options_json ? options_json : "{}");
        const double layer = options.value("layer_height", 0.2);
        const int walls = options.value("walls", 2);
        const int infill = options.value("infill", 15);
        if (layer < 0.08 || layer > 0.28 || walls < 1 || walls > 8 || infill < 0 || infill > 100)
            throw std::runtime_error("Invalid print settings");
        config.set_deserialize_strict("layer_height", std::to_string(layer));
        config.set_deserialize_strict("initial_layer_print_height", "0.2");
        config.set_deserialize_strict("wall_loops", std::to_string(walls));
        config.set_deserialize_strict("sparse_infill_density", std::to_string(infill) + "%");
        config.set_deserialize_strict("enable_support", options.value("supports", false) ? "1" : "0");
        config.set_deserialize_strict("curr_bed_type", "Textured PEI Plate");
        config.set_deserialize_strict("post_process", "");
        config.set_deserialize_strict("enable_prime_tower", "0");
        config.set_deserialize_strict("filename_format", "plate.gcode");
        config.normalize_fdm();
        job->print.set_plate_origin(Vec3d::Zero());
        job->print.set_status_callback([job](const PrintBase::SlicingStatus& status) {
            if (job->cancelled) throw CanceledException();
            if (status.percent >= 0) job->progress = std::clamp(status.percent / 100.f, 0.f, 0.98f);
        });
        job->print.apply(model, config);
        if (job->cancelled) throw CanceledException();
        auto problem = job->print.validate();
        if (!problem.string.empty()) throw std::runtime_error(problem.string);
        temporary = std::string(output_path) + ".partial.gcode";
        GCodeProcessorResult result;
        // Upstream's locale-initialization barrier uses the arena's concurrency.
        // Match it to the global cap so it cannot wait for unavailable workers.
        tbb::task_arena arena(4);
        arena.execute([&] {
            job->print.process();
            if (job->cancelled) throw CanceledException();
            job->print.export_gcode(temporary, &result);
        });
        if (job->cancelled) throw CanceledException();
        if (std::rename(temporary.c_str(), output_path) != 0)
            throw std::runtime_error("Could not finish the export file");
        job->result = nlohmann::json({{"path", output_path}, {"triangles", triangle_count}, {"engine", bs_engine_version()}}).dump();
        job->progress = 1;
        return 0;
    } catch (const CanceledException&) {
        job->error = "Slicing cancelled";
        if (!temporary.empty()) std::remove(temporary.c_str());
        return 2;
    } catch (const std::exception& e) {
        job->error = e.what();
    } catch (...) {
        job->error = "Unknown slicing error";
    }
    if (!temporary.empty()) std::remove(temporary.c_str());
    return 1;
}
