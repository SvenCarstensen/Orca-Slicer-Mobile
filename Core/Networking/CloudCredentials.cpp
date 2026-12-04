#include "CloudPrint.hpp"
#include <openssl/pem.h>
#include <openssl/rsa.h>
#include <openssl/x509v3.h>
#include <chrono>
#include <algorithm>
#include <iomanip>
#include <sstream>

namespace tablet::cloud {
namespace {
template<class T, void (*F)(T*)> using Ptr = std::unique_ptr<T, decltype(F)>;
std::string requiredPem(const Json& pem, const char* field) {
    if (!pem.contains(field) || !pem[field].is_string())
        throw std::runtime_error("Slicer-Zertifikat, RSA-Schlüssel und Sperrliste werden benötigt.");
    auto text = pem[field].get<std::string>();
    if (text.empty() || text.size() > 256 * 1024)
        throw std::runtime_error("Ungültige PEM-Dateigröße (maximal 256 KB je Datei).");
    return text;
}
std::string bioText(BIO* bio) {
    char* data = nullptr; const auto length = BIO_get_mem_data(bio, &data);
    return length > 0 ? std::string(data, length) : std::string{};
}
std::string date(const ASN1_TIME* time) {
    Ptr<BIO, BIO_free_all> bio(BIO_new(BIO_s_mem()), BIO_free_all);
    if (time) ASN1_TIME_print(bio.get(), time);
    return bioText(bio.get());
}
int noPassword(char*, int, int, void*) { return 0; }
}

SigningIdentity::SigningIdentity(const Json& pem) {
    const auto certificate = requiredPem(pem, "certificate");
    const auto privateKey = requiredPem(pem, "privateKey");
    const auto revocations = requiredPem(pem, "crl");
    Ptr<BIO, BIO_free_all> cb(BIO_new_mem_buf(certificate.data(), int(certificate.size())), BIO_free_all);
    Ptr<X509, X509_free> cert(PEM_read_bio_X509(cb.get(), nullptr, nullptr, nullptr), X509_free);
    Ptr<BIO, BIO_free_all> kb(BIO_new_mem_buf(privateKey.data(), int(privateKey.size())), BIO_free_all);
    key = std::shared_ptr<EVP_PKEY>(PEM_read_bio_PrivateKey(kb.get(), nullptr, noPassword, nullptr), EVP_PKEY_free);
    Ptr<BIO, BIO_free_all> rb(BIO_new_mem_buf(revocations.data(), int(revocations.size())), BIO_free_all);
    Ptr<X509_CRL, X509_CRL_free> crl(PEM_read_bio_X509_CRL(rb.get(), nullptr, nullptr, nullptr), X509_CRL_free);
    if (!cert) throw std::runtime_error("slicer_cert.pem enthält kein lesbares X.509-Zertifikat.");
    if (!key || EVP_PKEY_base_id(key.get()) != EVP_PKEY_RSA || EVP_PKEY_get_bits(key.get()) < 2048)
        throw std::runtime_error("slicer_key.pem muss einen unverschlüsselten privaten RSA-Schlüssel mit mindestens 2048 Bit enthalten.");
    if (X509_check_private_key(cert.get(), key.get()) != 1)
        throw std::runtime_error("Zertifikat und privater Schlüssel passen nicht zusammen.");
    if (!crl) throw std::runtime_error("slicer_crl.pem enthält keine lesbare X.509-Sperrliste.");
    if (X509_cmp_current_time(X509_get0_notBefore(cert.get())) >= 0 ||
        X509_cmp_current_time(X509_get0_notAfter(cert.get())) <= 0)
        throw std::runtime_error("Das Slicer-Zertifikat ist abgelaufen oder noch nicht gültig. Prüfe auch die iPad-Uhrzeit.");
    const uint32_t usage = X509_get_key_usage(cert.get());
    if (usage != UINT32_MAX && !(usage & KU_DIGITAL_SIGNATURE))
        throw std::runtime_error("Das Slicer-Zertifikat erlaubt keine digitalen Signaturen.");
    if (X509_NAME_cmp(X509_CRL_get_issuer(crl.get()), X509_get_issuer_name(cert.get())) != 0)
        throw std::runtime_error("Die Sperrliste gehört nicht zum Aussteller des Slicer-Zertifikats.");
    X509_REVOKED* revoked = nullptr;
    if (X509_CRL_get0_by_cert(crl.get(), &revoked, cert.get()) == 1)
        throw std::runtime_error("Das Slicer-Zertifikat ist in der importierten Sperrliste widerrufen.");
    if (X509_cmp_current_time(X509_CRL_get0_lastUpdate(crl.get())) >= 0)
        throw std::runtime_error("Die Sperrliste ist noch nicht gültig oder hat ein ungültiges Datum.");

    // Validate signatures when the issuer is included. This is a consistency
    // check, not a Bambu trust decision: only the service can grant acceptance.
    bool issuerVerified = false;
    while (auto* raw = PEM_read_bio_X509(cb.get(), nullptr, nullptr, nullptr)) {
        Ptr<X509, X509_free> issuer(raw, X509_free);
        if (X509_NAME_cmp(X509_get_subject_name(raw), X509_get_issuer_name(cert.get())) != 0) continue;
        Ptr<EVP_PKEY, EVP_PKEY_free> pub(X509_get_pubkey(raw), EVP_PKEY_free);
        if (!pub || X509_verify(cert.get(), pub.get()) != 1 || X509_CRL_verify(crl.get(), pub.get()) != 1)
            throw std::runtime_error("Die Zertifikats- oder Sperrlistensignatur ist ungültig.");
        issuerVerified = true;
        break;
    }
    Ptr<BIO, BIO_free_all> issuerName(BIO_new(BIO_s_mem()), BIO_free_all);
    X509_NAME_print_ex(issuerName.get(), X509_get_issuer_name(cert.get()), 0, XN_FLAG_RFC2253);
    Ptr<BIGNUM, BN_free> serial(ASN1_INTEGER_to_BN(X509_get_serialNumber(cert.get()), nullptr), BN_free);
    if (!serial) throw std::runtime_error("Zertifikatsseriennummer fehlt.");
    char* hex = BN_bn2hex(serial.get());
    std::string sn = hex ? hex : ""; OPENSSL_free(hex);
    std::transform(sn.begin(), sn.end(), sn.begin(), [](unsigned char c) { return std::tolower(c); });
    if (sn.size() % 2) sn.insert(sn.begin(), '0');
    certificationId = bioText(issuerName.get()) + ":" + sn;
    unsigned char digest[EVP_MAX_MD_SIZE]; unsigned int length = 0;
    X509_digest(cert.get(), EVP_sha256(), digest, &length);
    std::ostringstream fingerprint; fingerprint << std::hex << std::setfill('0');
    for (unsigned int i = 0; i < length; ++i) fingerprint << std::setw(2) << unsigned(digest[i]);
    Json warnings = Json::array();
    if (!issuerVerified) warnings.push_back("Ausstellerzertifikat fehlt: Signaturen der Zertifikatskette und Sperrliste sind lokal nicht verifizierbar.");
    const auto* next = X509_CRL_get0_nextUpdate(crl.get());
    if (!next || X509_cmp_current_time(next) <= 0)
        warnings.push_back("Die Sperrliste hat kein aktuelles Ablaufdatum. OBN beschreibt dies bei Bambu-Dateien; die Annahme durch die Cloud ist noch zu prüfen.");
    report = {{"ready", true}, {"fingerprint", fingerprint.str()}, {"expires", date(X509_get0_notAfter(cert.get()))},
              {"issuerVerified", issuerVerified}, {"warnings", warnings}, {"cloudVerified", false}};
}

void SigningIdentity::addHeaders(std::map<std::string, std::string>& headers) const {
    // OBN signing.cpp: RAW RSA/PKCS#1 v1.5 over decimal Unix milliseconds.
    // Do not hash this timestamp (MQTT uses a different, SHA-256 protocol).
    const auto ms = std::chrono::duration_cast<std::chrono::milliseconds>(std::chrono::system_clock::now().time_since_epoch()).count();
    const auto message = std::to_string(ms);
    Ptr<EVP_PKEY_CTX, EVP_PKEY_CTX_free> ctx(EVP_PKEY_CTX_new(key.get(), nullptr), EVP_PKEY_CTX_free);
    size_t size = 0;
    const auto* data = reinterpret_cast<const unsigned char*>(message.data());
    if (!ctx || EVP_PKEY_sign_init(ctx.get()) != 1 || EVP_PKEY_CTX_set_rsa_padding(ctx.get(), RSA_PKCS1_PADDING) != 1 ||
        EVP_PKEY_sign(ctx.get(), nullptr, &size, data, message.size()) != 1)
        throw std::runtime_error("Cloud-Signatur konnte nicht erzeugt werden.");
    std::vector<unsigned char> signature(size);
    if (EVP_PKEY_sign(ctx.get(), signature.data(), &size, data, message.size()) != 1)
        throw std::runtime_error("Cloud-Signatur konnte nicht erzeugt werden.");
    std::string b64(4 * ((size + 2) / 3) + 1, '\0');
    const int encoded = EVP_EncodeBlock(reinterpret_cast<unsigned char*>(b64.data()), signature.data(), int(size));
    b64.resize(encoded);
    headers["x-bbl-app-certification-id"] = certificationId;
    headers["x-bbl-device-security-sign"] = b64;
}
Json validateCredentials(const Json& pem) {
    try { return SigningIdentity(pem).report; }
    catch (const std::exception& e) { return {{"ready", false}, {"reason", e.what()}}; }
}
}
