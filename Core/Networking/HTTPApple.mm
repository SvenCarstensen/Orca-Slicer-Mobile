// Apple transport for Open Bamboo Networking. Verified system TLS, no redirects.
#import <Foundation/Foundation.h>
#include "CloudPrint.hpp"
#include <sstream>
#include <iomanip>
#include <chrono>

@interface TabletCloudDelegate : NSObject <NSURLSessionTaskDelegate>
@property(nonatomic, copy) void (^progress)(double);
@end
@implementation TabletCloudDelegate
- (void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task
 willPerformHTTPRedirection:(NSHTTPURLResponse*)response newRequest:(NSURLRequest*)request
 completionHandler:(void (^)(NSURLRequest*))completionHandler { completionHandler(nil); }
- (void)URLSession:(NSURLSession*)session task:(NSURLSessionTask*)task
 didSendBodyData:(int64_t)sent totalBytesSent:(int64_t)total totalBytesExpectedToSend:(int64_t)expected {
    if (expected > 0 && self.progress) self.progress(std::min(1.0, double(total)/double(expected)));
}
@end

namespace {
obn::http::Response send(const obn::http::Request& req, const std::string& path = {},
                         const std::function<void(double)>& progress = {}) {
    @autoreleasepool {
        obn::http::Response result;
        NSURL* url=[NSURL URLWithString:[NSString stringWithUTF8String:req.url.c_str()]];
        if (!url || ![url.scheme isEqualToString:@"https"] || !url.host.length || url.user || url.password || req.insecure) {
            result.error="Cloud requests require verified HTTPS"; return result;
        }
        NSMutableURLRequest* r=[NSMutableURLRequest requestWithURL:url];
        r.timeoutInterval=std::max(1,req.timeout_s);
        NSArray* methods=@[@"GET",@"POST",@"PUT",@"DELETE",@"PATCH"];
        r.HTTPMethod=methods[int(req.method)];
        for (auto& h:req.headers) [r setValue:[NSString stringWithUTF8String:h.second.c_str()] forHTTPHeaderField:[NSString stringWithUTF8String:h.first.c_str()]];
        if(!req.no_default_accept && ![r valueForHTTPHeaderField:@"Accept"]) [r setValue:@"application/json" forHTTPHeaderField:@"Accept"];
        if(!req.body.empty()) {
            r.HTTPBody=[NSData dataWithBytes:req.body.data() length:req.body.size()];
            if(!req.no_default_content_type && ![r valueForHTTPHeaderField:@"Content-Type"]) [r setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
        }
        auto sem=dispatch_semaphore_create(0);
        __block NSData* bytes=nil; __block NSHTTPURLResponse* response=nil; __block NSError* failure=nil;
        NSURLSessionConfiguration* cfg=[NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.HTTPShouldSetCookies=NO;
        cfg.URLCredentialStorage=nil;
        cfg.timeoutIntervalForResource=std::max(1,req.timeout_s);
        TabletCloudDelegate* delegate=[TabletCloudDelegate new];
        if (progress) delegate.progress=^(double value) { progress(value); };
        NSURLSession* session=[NSURLSession sessionWithConfiguration:cfg delegate:delegate delegateQueue:nil];
        void (^completion)(NSData*, NSURLResponse*, NSError*)=^(NSData* data, NSURLResponse* res, NSError* err) {
            bytes=data;response=(NSHTTPURLResponse*)res;failure=err;dispatch_semaphore_signal(sem);
        };
        NSURLSessionTask* task;
        if (path.empty()) task=[session dataTaskWithRequest:r completionHandler:completion];
        else task=[session uploadTaskWithRequest:r fromFile:[NSURL fileURLWithPath:[NSString stringWithUTF8String:path.c_str()]] completionHandler:completion];
        [task resume];
        const auto deadline=std::chrono::steady_clock::now()+std::chrono::seconds(req.timeout_s+2);
        bool interrupted=false;
        while(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,250*NSEC_PER_MSEC))) {
            if(tablet::cloud::isCancelled() || std::chrono::steady_clock::now()>deadline) {
                [task cancel]; interrupted=true;
                // Wait for completion before releasing captured callbacks/credentials.
            }
        }
        [session finishTasksAndInvalidate];
        if(interrupted || failure) { result.error="Cloud transport interrupted";return result; }
        result.status_code=response.statusCode;
        if(bytes.length>16*1024*1024) { result.error="Cloud response exceeds 16 MB";return result; }
        if(bytes.length)result.body.assign(static_cast<const char*>(bytes.bytes),bytes.length);
        if(response.MIMEType)result.content_type=response.MIMEType.UTF8String;
        return result;
    }
}
}
namespace obn::http {
void global_init() {}
std::string url_encode(const std::string& value) {
    std::ostringstream s; s << std::hex << std::uppercase;
    for (unsigned char c : value) {
        if (isalnum(c) || c=='-' || c=='_' || c=='.' || c=='~') s << c;
        else s << '%' << std::setw(2) << std::setfill('0') << unsigned(c);
    }
    return s.str();
}
std::string redact_secret_headers(const std::string&) { return "[headers omitted]"; }
Response perform(const Request& req) { return send(req); }
Response get_json(const std::string& url,const std::map<std::string,std::string>& headers,const std::string& ca) {
    Request r;r.url=url;r.headers=headers;r.ca_file=ca;return perform(r);
}
Response post_json(const std::string& url,const std::string& body,const std::map<std::string,std::string>& headers,const std::string& ca) {
    Request r;r.method=Method::POST;r.url=url;r.body=body;r.headers=headers;r.ca_file=ca;return perform(r);
}
}
namespace tablet::cloud {
obn::http::Response uploadFile(const std::string& url, const std::string& path,
                               const std::function<void(double)>& progress) {
    obn::http::Request r; r.method=obn::http::Method::PUT;r.url=url;r.timeout_s=600;
    r.no_default_accept=true;r.no_default_content_type=true;
    // S3 signature V2 covers an EMPTY content type. Do not send API tokens here.
    r.headers["Content-Type"]="";r.headers["Expect"]="";
    if (isCancelled()) { obn::http::Response result;result.error="Cancelled";return result; }
    return send(r,path,progress);
}
}
