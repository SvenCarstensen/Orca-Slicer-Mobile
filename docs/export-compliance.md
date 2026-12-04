# Encryption documentation for TestFlight

Status: December 4, 2026. **Technical preparation only; no ANSSI declaration or approval has been submitted or obtained by this project.**

## Current App Store Connect requirement

The initial release includes standard cryptographic algorithms outside Apple's operating system. The maintainer explicitly requested that the first TestFlight build also support testers in France. With those answers, App Store Connect requires a **French encryption declaration approval** file and disables Save until it is attached. The build upload itself has succeeded; this documentation step still blocks completion of export compliance and external beta review.

Apple documents this requirement for industry-standard encryption implemented outside the operating system in its [encryption documentation reference](https://developer.apple.com/help/app-store-connect/reference/app-information/export-compliance-documentation-for-encryption/). The relevant French authority is [ANSSI](https://cyber.gouv.fr/reglementation/reglementation-identite-confiance-numerique/controles-reglementaires-cryptographie/controle-moyen-de-cryptologie/). Its [online declaration procedure](https://demarche.numerique.gouv.fr/commencer/declaration-relative-a-un-moyen-de-cryptologie) lists the required company and product documents. A draft technical description is not an approval and must not be uploaded as one.

## Product and supplier facts for a filing

| Field | Current information |
| --- | --- |
| Supplier / maintainer | AppCreation GmbH, Germany |
| Contact | mail@appcreation.de |
| Website | https://www.appcreation.de |
| Product | Bambu Studio for iPad, independent and unofficial; not a Bambu Lab product or endorsement |
| Version | 0.3.0, TestFlight build 5 |
| App identifier | `de.appcreation.bambustudioipad` |
| Platform | iPadOS 18.0 or later, arm64, iPad only |
| Intended price | Free |
| Primary function | Prepare 3D models, slice locally, preview toolpaths, and communicate with user-owned 3D printers |
| Source | https://github.com/SvenCarstensen/BambuStudio-for-iPad |

## Cryptographic implementation evidence

- OpenSSL **3.5.10**, pinned source commit `938b2b47eb2a7c2d12fd0f23aa14b560249883ca`, is built and statically linked by `scripts/build_network.py` and `Core/Networking/CMakeLists.txt`. Both SSL and Crypto are linked; this is not operating-system-only encryption.
- Open Bamboo Networking and the MQTT implementation use TLS for printer/service connections. Printer file transfer and supported camera protocols also use encrypted connections. HTTPS account/API requests additionally use Apple's networking stack in `Core/Networking/HTTPApple.mm`.
- `Core/Networking/CloudCredentials.cpp` parses X.509 certificates and CRLs, computes SHA-256 certificate fingerprints, and includes RSA PKCS#1 signature operations. Imported RSA keys must be at least 2048 bits. No production Bambu Lab private key is shipped; cloud printing remains unavailable without an accepted application identity.
- `app/ios/Runner/MobileServices.swift` stores account sessions and optional imported signing credentials in Apple's Keychain. Local model editing and slicing do not require a cloud connection.
- No custom cryptographic primitive is implemented in the app adapters. The application-specific printer authentication format uses standard RSA primitives. Actual negotiated TLS versions/cipher suites depend on the linked library, protocol configuration, and peer; the minimum RSA import size is not a claim about a maximum supported key length.

Before a regulatory filing, complete the protocol/cipher and maximum-key-length inventory for this exact binary and have the supplier validate the declaration. Do not infer a legal exemption or a cryptographic certification from the app's non-security primary purpose.

## Documents and remaining steps

The repository already provides the product description ([README](../README.md)), technical architecture and limitations ([desktop parity](desktop-parity.md)), [user guide](user-guide.md), [privacy information](privacy.md), and [beta release notes](testflight.md).

The ANSSI procedure additionally lists a company presentation and a recent company-register extract (or equivalent for a foreign company). These corporate documents, the completed declaration, and the authority's resulting documentation are not included here. The supplier must supply/approve the corporate and regulatory information and obtain the applicable document. Once available, attach the actual French declaration approval in App Store Connect, finish export compliance for build 5, and submit build 5 to TestFlight Beta App Review for the **Early iPad Testers** group. Approval is still required before external installation.
