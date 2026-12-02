// Apple transport for Open Bamboo Networking's HTTP contract. System TLS trust.
#import <Foundation/Foundation.h>
#include "obn/http_client.hpp"
#include <sstream>
#include <iomanip>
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
Response perform(const Request& req) {
    @autoreleasepool {
        Response result;
        NSURL* url=[NSURL URLWithString:[NSString stringWithUTF8String:req.url.c_str()]];
        // Never downgrade API authentication to cleartext.
        if (!url || ![url.scheme isEqualToString:@"https"] || req.insecure) {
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
        NSURLSession* session=[NSURLSession sessionWithConfiguration:cfg];
        NSURLSessionDataTask* task=[session dataTaskWithRequest:r completionHandler:^(NSData* data,NSURLResponse* res,NSError* err) {
            bytes=data;response=(NSHTTPURLResponse*)res;failure=err;dispatch_semaphore_signal(sem);
        }];
        [task resume];
        if(dispatch_semaphore_wait(sem,dispatch_time(DISPATCH_TIME_NOW,int64_t(req.timeout_s+2)*NSEC_PER_SEC))) {
            [task cancel]; [session invalidateAndCancel]; result.error="Cloud request timed out";return result;
        }
        [session finishTasksAndInvalidate];
        if(failure) { result.error="Cloud transport failed ("+std::to_string(failure.code)+")";return result; }
        result.status_code=response.statusCode;
        if(bytes.length>16*1024*1024) { result.error="Cloud response exceeds 16 MB";return result; }
        if(bytes.length)result.body.assign(static_cast<const char*>(bytes.bytes),bytes.length);
        if(response.MIMEType)result.content_type=response.MIMEType.UTF8String;
        return result;
    }
}
Response get_json(const std::string& url,const std::map<std::string,std::string>& headers,const std::string& ca) {
    Request r;r.url=url;r.headers=headers;r.ca_file=ca;return perform(r);
}
Response post_json(const std::string& url,const std::string& body,const std::map<std::string,std::string>& headers,const std::string& ca) {
    Request r;r.method=Method::POST;r.url=url;r.body=body;r.headers=headers;r.ca_file=ca;return perform(r);
}
}
