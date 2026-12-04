// Offline contract tests: only scripted HTTP responses and freshly generated TEST keys.
#include "CloudPrint.hpp"
#include "obn/cloud_auth.hpp"
#include <openssl/pem.h>
#include <openssl/rsa.h>
#include <fstream>
#include <iostream>
#include <filesystem>
#include <chrono>
using Json=nlohmann::json;
using Request=obn::http::Request;
using Response=obn::http::Response;
using Method=obn::http::Method;
namespace {
std::vector<Request> requests;
std::vector<std::string> uploads;
std::string mode;
bool cancelled=false;
int checks=0;
void check(bool value,const char* label) {++checks;if(!value)throw std::runtime_error(label);}
std::string read(const std::filesystem::path& path) {std::ifstream f(path);return {std::istreambuf_iterator<char>(f),{}};}
Response ok(Json body) {Response r;r.status_code=200;r.body=body.dump();return r;}
Json pem;
void verifySignature(const Request& r) {
    check(r.headers.at("X-BBL-Client-Name")=="BambuStudio","client name");
    const auto signature=r.headers.at("x-bbl-device-security-sign");
    std::vector<unsigned char> decoded(signature.size());
    int size=EVP_DecodeBlock(decoded.data(),reinterpret_cast<const unsigned char*>(signature.data()),int(signature.size()));
    for(auto i=signature.rbegin();i!=signature.rend()&&*i=='=';++i)--size;
    auto cert=pem["certificate"].get<std::string>();
    auto* bio=BIO_new_mem_buf(cert.data(),int(cert.size()));
    auto* x509=PEM_read_bio_X509(bio,nullptr,nullptr,nullptr);BIO_free(bio);
    auto* pub=X509_get_pubkey(x509);auto* ctx=EVP_PKEY_CTX_new(pub,nullptr);
    EVP_PKEY_verify_recover_init(ctx);EVP_PKEY_CTX_set_rsa_padding(ctx,RSA_PKCS1_PADDING);
    size_t recoveredSize=512;std::vector<unsigned char> recovered(recoveredSize);
    check(EVP_PKEY_verify_recover(ctx,recovered.data(),&recoveredSize,decoded.data(),size)==1,"raw RSA proof verifies");
    std::string ts(recovered.begin(),recovered.begin()+recoveredSize);
    const auto now=std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now().time_since_epoch()).count();
    check(std::abs(now-std::stoll(ts))<10000,"proof carries current milliseconds, not a hash");
    check(r.headers.at("x-bbl-app-certification-id")=="CN=Tablet TEST CA:1000","HTTP certificate ID serialization");
    EVP_PKEY_CTX_free(ctx);EVP_PKEY_free(pub);X509_free(x509);
}
}
namespace obn::cloud {
std::string api_host(const std::string& region) {return region=="CN"?"https://api.bambulab.cn":"https://api.bambulab.com";}
std::map<std::string,std::string> bbl_headers(const std::string& token,const std::string& uid) {
    return {{"Authorization","Bearer "+token},{"X-BBL-Client-Name","OpenBambooNetworking"},{"X-BBL-OS-Type","macos"},{"X-BBL-User-ID",uid}};
}
}
namespace obn::http {
std::string url_encode(const std::string& text) {return text;}
Response perform(const Request& r) {
    requests.push_back(r);
    if(r.url.find("/user/bind")!=std::string::npos) return ok({{"devices",Json::array({{{"dev_id",mode=="unbound"?"OTHER":"TEST"},{"online",mode!="offline"},{"dev_product_name",mode=="mismatch"?"A1":"P1S"}}})}});
    if(r.url.find("/user/project/")!=std::string::npos) {
        check(r.method==Method::PATCH,"register uploaded model");
        auto body=Json::parse(r.body);
        check(body["profile_print_3mf"][0]["plate_idx"]==1,"one-based plate index");
        check(body["profile_print_3mf"][0]["md5"].get<std::string>().size()==32,"file checksum");
        return ok({});
    }
    if(r.url.find("/user/project")!=std::string::npos) return ok({{"project_id","42"},{"model_id","43"},{"profile_id","44"},{"upload_ticket","ticket"},{"upload_url","https://storage.invalid/config?Signature=fixture"}});
    if(r.url.find("/user/notification")!=std::string::npos) return ok({{"message","success"}});
    if(r.url.find("/user/upload?")!=std::string::npos) return ok({{"urls",Json::array({{{"url","https://storage.invalid/model?Signature=fixture"}}})}});
    if(r.url.find("/my/task")!=std::string::npos) {
        verifySignature(r);
        const auto body=Json::parse(r.body);
        check(body["mode"]=="cloud_file","pure cloud dispatch");
        check(body["deviceId"]=="TEST" && body["profileId"]==44,"correct target and numeric profile");
        check(body["amsMapping"]==Json::array({0,5}),"AMS preserved");
        check(body["amsMapping2"][1]==Json({{"amsId",1},{"slotId",1}}),"OBN AMS translation");
        check(body["bedLeveling"]==true,"leveling option");
        if(mode=="timeout") {Response out;out.error="timeout";return out;}
        if(mode=="403") {Response out;out.status_code=403;return out;}
        if(mode=="500") {Response out;out.status_code=500;return out;}
        if(mode=="malformed") {Response out;out.status_code=200;out.body="not json";return out;}
        return ok({{"id",12345}});
    }
    throw std::runtime_error("Unexpected endpoint");
}
}
namespace tablet::cloud {
Response uploadFile(const std::string& url,const std::string& path,const std::function<void(double)>& progress) {
    uploads.push_back(url);check(std::filesystem::file_size(path)>0,"streamable file");progress(.5);
    if(mode=="cancel")cancelled=true;
    if(mode=="uploadFailure") {Response out;out.status_code=403;return out;}
    return ok({});
}
}
int main(int argc,char** argv) {
    try {
        const std::filesystem::path base=argv[1];pem=Json::parse(read(base/"fixture.json"));
        check(tablet::cloud::validateCredentials(pem)["ready"]==true,"matching test chain accepted locally");
        check(tablet::cloud::validateCredentials(pem)["issuerVerified"]==true,"issuer signature verified");
        auto bad=pem;bad["privateKey"]=read(base/"expired-key.pem");
        check(tablet::cloud::validateCredentials(bad)["ready"]==false,"mismatched key rejected");
        bad=pem;bad["crl"]=read(base/"revoked.pem");
        check(tablet::cloud::validateCredentials(bad)["ready"]==false,"revoked certificate rejected");
        bad=pem;bad["certificate"]=read(base/"expired.pem");bad["privateKey"]=read(base/"expired-key.pem");
        check(tablet::cloud::validateCredentials(bad)["ready"]==false,"expired certificate rejected");
        bad=pem;bad["crl"]="not PEM";
        check(tablet::cloud::validateCredentials(bad)["ready"]==false,"invalid CRL rejected");
        Json request={{"signing",pem},{"accessToken","TEST-TOKEN"},{"uid","1"},{"deviceId","TEST"},{"printerModel","Bambu Lab P1S"},
            {"path",(base/"package.gcode.3mf").string()},{"name","Offline test"},{"amsMapping",Json::array({0,5})},{"bedLeveling",true}};
        for(const auto& scenario:{"success","CN","offline","mismatch","unbound","timeout","403","500","malformed","cancel","uploadFailure","certRejected"}) {
            mode=scenario;cancelled=false;requests.clear();uploads.clear();bool prepareCalled=false;
            request["region"]=mode=="CN"?"CN":"GLOBAL";
            Json result;bool failed=false;
            try {
                result=tablet::cloud::print(request,[](const std::string&,double){},[]{return cancelled;},[&]{
                    prepareCalled=true;if(mode=="certRejected")throw std::runtime_error("rejected test cert");
                });
            } catch(const std::exception&) {failed=true;}
            int dispatches=0;for(const auto& r:requests)if(r.url.find("/my/task")!=std::string::npos)++dispatches;
            check(dispatches<=1,"never retries dispatch");
            if(mode=="success" || mode=="CN") {
                check(!failed && result["outcome"]=="submitted" && result["taskId"]=="12345","accepted task");
                check(uploads.size()==2 && requests.size()==7 && prepareCalled,"OBN upload sequence and certificate preflight");
                check(requests.front().url.find(mode=="CN"?"bambulab.cn":"bambulab.com")!=std::string::npos,"region routing");
            } else if(mode=="timeout" || mode=="500" || mode=="malformed") {
                check(!failed && result["outcome"]=="unknown" && dispatches==1,"uncertain dispatch remains unknown");
            } else {
                check(failed,"failure surfaced");
                if(mode!="403")check(dispatches==0,"failure prevents print dispatch");
                if(mode=="offline" || mode=="mismatch" || mode=="unbound" || mode=="certRejected")check(uploads.empty(),"preflight prevents geometry upload");
            }
        }
        std::cout<<checks<<" offline cloud protocol/crypto checks passed\n";
    } catch(const std::exception& e) {std::cerr<<"FAIL: "<<e.what()<<"\n";return 1;}
}
