# Credits and third-party notices

MangaPad+ and the adapted reader code from [MangaPad](https://github.com/aloadir/MangaPad) are copyright © 2026 aloadir under the [MIT license](LICENSE). The application package includes the following upstream notices under `/Applications/MangaPadPlus.app/Licenses/`.

| Component | Use | Bundled notice |
| --- | --- | --- |
| [curl](https://github.com/curl/curl) | HTTP transfers | curl-COPYING.txt |
| [Mbed TLS](https://github.com/Mbed-TLS/mbedtls) | TLS and certificate verification | tls-LICENSE.txt |
| [libwebp](https://github.com/webmproject/libwebp) | Image decoding | webp-COPYING.txt and webp-PATENTS.txt |
| [libavif](https://github.com/AOMediaCodec/libavif) | AVIF parsing, conversion and bundled scaling code | avif-LICENSE.txt |
| [dav1d](https://github.com/videolan/dav1d) | AV1 decoding | dav1d-COPYING.txt |
| [zlib](https://github.com/madler/zlib) | ZIP decompression | zlib-LICENSE.txt |

The certificate bundle is obtained through [certifi](https://github.com/certifi/python-certifi) at build time. The [Mozilla CA certificate collection](https://www.mozilla.org/en-US/about/governance/policies/security-group/certs/) is available under the [Mozilla Public License 2.0](https://www.mozilla.org/MPL/2.0/). The system package may supply the distribution trust store.

The build uses Clang/LLVM, libdispatch, apple-libtapi, cctools-port and ldid. The iOS SDK and Apple system frameworks remain subject to Apple's terms. The release does not bundle the SDK or the host toolchain. See the pinned revisions in tools/setup.sh, tools/dispatch.sh and tools/libraries.sh.

Catalog metadata, artwork and translations remain with their respective rights holders. MangaPad+ is independent of the listed services. Chapter listings identify translation groups when the source supplies them.
