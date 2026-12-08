# bump: alpine /ALPINE_VERSION=alpine:([\d.]+)/ docker:alpine|^3
# bump: alpine link "Release notes" https://alpinelinux.org/posts/Alpine-$LATEST-released.html
ARG ALPINE_VERSION=alpine:3.25.0
# retry every error, also a failed tls handshake, which wget does not retry
ARG CURL_OPTS="--fail --location --retry 9 --retry-all-errors --connect-timeout 10"
# --no-same-owner as we don't care about uid/gid even if we run as root. fixes invalid gid/uid issue.
ARG TAR_OPTS="--no-same-owner --extract --file"
# Alpine Package Keeper options
ARG APK_OPTS=""

# fetches the package index once for every stage that installs packages
FROM $ALPINE_VERSION AS apk-base
ARG APK_OPTS
RUN apk update $APK_OPTS

# autoreconf needs gettext-dev, whose libintl.h redirects gettext to libintl_ symbols; kept out of the builder so no other recipe compiles against it
FROM apk-base AS zvbi
RUN apk add $APK_OPTS curl autoconf automake libtool gettext-dev
# bump: zvbi /ZVBI_VERSION=([\d.]+)/ https://github.com/zapping-vbi/zvbi.git|*
# bump: zvbi after ./hashupdate Dockerfile ZVBI $LATEST
# bump: zvbi link "NEWS" https://github.com/zapping-vbi/zvbi/blob/main/NEWS
ARG ZVBI_VERSION=0.2.46
ARG ZVBI_URL="https://github.com/zapping-vbi/zvbi/archive/refs/tags/v$ZVBI_VERSION.tar.gz"
ARG ZVBI_FILE="zvbi.$ZVBI_VERSION.tar.gz"
ARG ZVBI_SHA256=817a26118e2654155ee761cd39414885986a4315fdb6617af5314090ddfffd10
ARG CURL_OPTS
ARG TAR_OPTS
RUN \
  curl -o $ZVBI_FILE $CURL_OPTS "$ZVBI_URL" && \
  echo "$ZVBI_SHA256  $ZVBI_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $ZVBI_FILE && mv zvbi-* zvbi && cd zvbi && \
  autoreconf -fiv

FROM apk-base AS builder

RUN apk add $APK_OPTS \
  coreutils \
  pkgconfig \
  curl \
  rust cargo cargo-c \
  openssl-dev openssl-libs-static \
  ca-certificates \
  bash \
  tar \
  build-base \
  autoconf automake \
  libtool \
  diffutils \
  cmake meson ninja \
  git \
  yasm nasm \
  jq \
  zlib-dev zlib-static \
  bzip2-dev bzip2-static \
  libxml2-dev libxml2-static \
  expat-dev expat-static \
  fontconfig-dev fontconfig-static \
  freetype freetype-dev freetype-static \
  libpng-dev libpng-static \
  fribidi-dev fribidi-static \
  brotli-dev brotli-static \
  fftw-dev fftw-static \
  xz-dev xz-static \
  # needed by vmaf
  xxd \
  # needed by glib
  python3 py3-packaging \
  pcre2-dev pcre2-static libffi-dev \
  musl-libintl \
  # needed by cairo
  pixman-dev pixman-static \
  # needed by librtmp
  linux-headers \
  # needed by rubberband
  libsamplerate-dev libsamplerate-static \
  # needed by curl
  nghttp2-dev nghttp2-static \
  nghttp3-dev nghttp3-static \
  zstd-dev zstd-static \
  libidn2-dev libidn2-static libunistring-static \
  libpsl-dev libpsl-static \
  # needed by x265
  numactl-dev \
  # needed by ffmpeg
  texinfo \
  soxr-dev soxr-static \
  vo-amrwbenc-dev vo-amrwbenc-static \
  snappy snappy-dev snappy-static

# -O3 makes sure we compile with optimization. setting CFLAGS/CXXFLAGS seems to override
# default automake cflags.
# -static-libgcc is needed to make gcc not include gcc_s as "as-needed" shared library which
# cmake will include as a implicit library.
# other options to get hardened build (same as ffmpeg hardened)
ARG CFLAGS="-O3 -static-libgcc -fno-strict-overflow -fstack-protector-all -fPIC"
ARG CXXFLAGS="-O3 -static-libgcc -fno-strict-overflow -fstack-protector-all -fPIC"
ARG LDFLAGS="-Wl,-z,relro,-z,now"
ARG CMAKE_COMMON_FLAGS="-DCMAKE_VERBOSE_MAKEFILE=ON -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DCMAKE_INSTALL_LIBDIR=lib"

ARG CURL_OPTS
ARG TAR_OPTS

# before aom as libvmaf uses it
# bump: vmaf /VMAF_VERSION=([\d.]+)/ https://github.com/Netflix/vmaf.git|*
# bump: vmaf after ./hashupdate Dockerfile VMAF $LATEST
# bump: vmaf link "Release" https://github.com/Netflix/vmaf/releases/tag/v$LATEST
# bump: vmaf link "Source diff $CURRENT..$LATEST" https://github.com/Netflix/vmaf/compare/v$CURRENT..v$LATEST
ARG VMAF_VERSION=3.2.1
ARG VMAF_URL="https://github.com/Netflix/vmaf/archive/refs/tags/v$VMAF_VERSION.tar.gz"
ARG VMAF_FILE="vmaf.$VMAF_VERSION.tar.gz"
ARG VMAF_SHA256=5df7386911bc15fd1ca783132528748d219768ae4fc5f8e0b61184f041648092
RUN \
  curl -o $VMAF_FILE $CURL_OPTS "$VMAF_URL" && \
  echo "$VMAF_SHA256  $VMAF_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $VMAF_FILE && cd vmaf-*/libvmaf && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Dbuilt_in_models=true \
    -Denable_tests=false \
    -Denable_docs=false \
    -Denable_tools=false \
    -Denable_avx512=true \
    -Denable_float=true && \
  ninja -j$(nproc) -vC build install && \
# extra libs stdc++ is for vmaf https://github.com/Netflix/vmaf/issues/788
  sed -i 's/-lvmaf /-lvmaf -lstdc++ /' /usr/local/lib/pkgconfig/libvmaf.pc

# own build as alpine glib links with libmount etc
# bump: glib /GLIB_VERSION=([\d.]+)/ https://gitlab.gnome.org/GNOME/glib.git|^2
# bump: glib after ./hashupdate Dockerfile GLIB $LATEST
# bump: glib link "NEWS" https://gitlab.gnome.org/GNOME/glib/-/blob/main/NEWS?ref_type=heads
ARG GLIB_VERSION=2.91.0
ARG GLIB_URL="https://download.gnome.org/sources/glib/${GLIB_VERSION%.*}/glib-$GLIB_VERSION.tar.xz"
ARG GLIB_FILE="glib.$GLIB_VERSION.tar.xz"
ARG GLIB_SHA256=f1bd54b70a58aabd408adf9bb48c5e9e2dfa7894c4c5be26ba508f088a704dcf
RUN \
  curl -o $GLIB_FILE $CURL_OPTS "$GLIB_URL" && \
  echo "$GLIB_SHA256  $GLIB_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $GLIB_FILE && cd glib-* && \
  # fail instead of downloading a dependency that no apk package provides
  meson setup build \
    --wrap-mode=nodownload \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Dtests=false \
    -Dsysprof=disabled \
    -Dglib_debug=disabled \
    -Dlibmount=disabled && \
  # only the targets with the install tags devel and bin-devel: libraries, headers, .pc files and build tools
  ninja -j$(nproc) -vC build $(jq -r --arg b "$PWD/build/" '.targets | to_entries[] | select(.value.tag == "devel" or .value.tag == "bin-devel") | .key | ltrimstr($b)' build/meson-info/intro-install_plan.json) && \
  meson install -C build --no-rebuild --tags devel,bin-devel && \
# exported symbols keep rust thread locals as unresolved relocations that a static pie never applies
  sed -i 's/-Wl,--export-dynamic//' /usr/local/lib/pkgconfig/gmodule-2.0.pc /usr/local/lib/pkgconfig/gmodule-export-2.0.pc

# bump: harfbuzz /LIBHARFBUZZ_VERSION=([\d.]+)/ https://github.com/harfbuzz/harfbuzz.git|*
# bump: harfbuzz after ./hashupdate Dockerfile LIBHARFBUZZ $LATEST
# bump: harfbuzz link "NEWS" https://github.com/harfbuzz/harfbuzz/blob/main/NEWS
ARG LIBHARFBUZZ_VERSION=15.2.0
ARG LIBHARFBUZZ_URL="https://github.com/harfbuzz/harfbuzz/releases/download/$LIBHARFBUZZ_VERSION/harfbuzz-$LIBHARFBUZZ_VERSION.tar.xz"
ARG LIBHARFBUZZ_FILE="libharfbuzz.$LIBHARFBUZZ_VERSION.tar.xz"
ARG LIBHARFBUZZ_SHA256=e2ec49090744383cdbe7df808c1cedaafba06a97be8dc4211fe546ba585f12cb
RUN \
  curl -o $LIBHARFBUZZ_FILE $CURL_OPTS "$LIBHARFBUZZ_URL" && \
  echo "$LIBHARFBUZZ_SHA256  $LIBHARFBUZZ_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBHARFBUZZ_FILE && cd harfbuzz-* && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Dgobject=disabled \
    -Dsubset=disabled \
    -Draster=disabled \
    -Dvector=disabled \
    -Dgpu=disabled \
    -Dtests=disabled \
    -Dutilities=disabled && \
  ninja -j$(nproc) -vC build install

# bump: cairo /CAIRO_VERSION=([\d.]+)/ https://gitlab.freedesktop.org/cairo/cairo.git|^1
# bump: cairo after ./hashupdate Dockerfile CAIRO $LATEST
# bump: cairo link "NEWS" https://gitlab.freedesktop.org/cairo/cairo/-/blob/master/NEWS?ref_type=heads
ARG CAIRO_VERSION=1.18.6
ARG CAIRO_URL="https://cairographics.org/releases/cairo-$CAIRO_VERSION.tar.xz"
ARG CAIRO_FILE="cairo.$CAIRO_VERSION.tar.xz"
ARG CAIRO_SHA256=1c767308174337a74694da0f3ec069c271452163a1ef4540964c50c301f157d4
RUN \
  curl -o $CAIRO_FILE $CURL_OPTS "$CAIRO_URL" && \
  echo "$CAIRO_SHA256  $CAIRO_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $CAIRO_FILE && cd cairo-* && \
  # fail instead of downloading a dependency that no apk package provides
  meson setup build \
    --wrap-mode=nodownload \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Dtests=disabled \
    -Dtee=disabled \
    -Dquartz=disabled \
    -Dxcb=disabled \
    -Dxlib=disabled \
    -Dxlib-xcb=disabled && \
  ninja -j$(nproc) -vC build install

# TODO: there is weird "1.90" tag, skip it
# bump: pango /PANGO_VERSION=([\d.]+)/ https://github.com/GNOME/pango.git|/\d+\.\d+\.\d+/|*
# bump: pango after ./hashupdate Dockerfile PANGO $LATEST
# bump: pango link "NEWS" https://gitlab.gnome.org/GNOME/pango/-/blob/main/NEWS?ref_type=heads
ARG PANGO_VERSION=1.59.0
ARG PANGO_URL="https://download.gnome.org/sources/pango/${PANGO_VERSION%.*}/pango-$PANGO_VERSION.tar.xz"
ARG PANGO_FILE="pango.$PANGO_VERSION.tar.xz"
ARG PANGO_SHA256=83e24a8cb7fa42c7a679789bd9793179c9f1777524f25e301b77efd7d1f2bbc0
RUN \
  curl -o $PANGO_FILE $CURL_OPTS "$PANGO_URL" && \
  echo "$PANGO_SHA256  $PANGO_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $PANGO_FILE && cd pango-* && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Dintrospection=disabled \
    -Dbuild-testsuite=false \
    -Dbuild-examples=false \
    -Dgtk_doc=false && \
  ninja -j$(nproc) -vC build install

# before librsvg, which uses it for avif
# bump: dav1d /DAV1D_VERSION=([\d.]+)/ fetch:https://download.videolan.org/pub/videolan/dav1d/last/|/dav1d-([\d.]+)\.tar\.xz/
# bump: dav1d after ./hashupdate Dockerfile DAV1D $LATEST
# bump: dav1d link "Release notes" https://code.videolan.org/videolan/dav1d/-/tags/$LATEST
ARG DAV1D_VERSION=1.5.5
ARG DAV1D_URL="https://download.videolan.org/pub/videolan/dav1d/$DAV1D_VERSION/dav1d-$DAV1D_VERSION.tar.xz"
ARG DAV1D_FILE="dav1d.$DAV1D_VERSION.tar.xz"
ARG DAV1D_SHA256=ca96b1d0ba3f01f55de7231d775892b64994ba061aaeeaaa4f662a390b3abf9e
RUN \
  curl -o $DAV1D_FILE $CURL_OPTS "$DAV1D_URL" && \
  echo "$DAV1D_SHA256  $DAV1D_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $DAV1D_FILE && cd dav1d-* && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Denable_tools=false \
    -Denable_tests=false && \
  ninja -j$(nproc) -vC build install

# bump: librsvg /LIBRSVG_VERSION=([\d.]+)/ https://gitlab.gnome.org/GNOME/librsvg.git|^2
# bump: librsvg after ./hashupdate Dockerfile LIBRSVG $LATEST
# bump: librsvg link "NEWS" https://gitlab.gnome.org/GNOME/librsvg/-/blob/master/NEWS
ARG LIBRSVG_VERSION=2.63.4
ARG LIBRSVG_URL="https://download.gnome.org/sources/librsvg/${LIBRSVG_VERSION%.*}/librsvg-$LIBRSVG_VERSION.tar.xz"
ARG LIBRSVG_FILE="librsvg.$LIBRSVG_VERSION.tar.xz"
ARG LIBRSVG_SHA256=31f07d9350dad3f8964fd613c31309ac160fdef13dfac59df6fd082de78d6e8f
RUN \
  curl -o $LIBRSVG_FILE $CURL_OPTS "$LIBRSVG_URL" && \
  echo "$LIBRSVG_SHA256  $LIBRSVG_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBRSVG_FILE && cd librsvg-* && \
  # workaround for https://gitlab.gnome.org/GNOME/librsvg/-/issues/1158
  sed -i "/^if host_system in \['windows'/s/, 'linux'//" meson.build && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Ddocs=disabled \
    -Davif=enabled \
    -Dintrospection=disabled \
    -Dpixbuf=disabled \
    -Dpixbuf-loader=disabled \
    -Dvala=disabled \
    -Drsvg-convert=disabled \
    -Dtests=false && \
  ninja -j$(nproc) -vC build install

# build after libvmaf
# bump: aom /AOM_VERSION=([\d.]+)/ fetch:https://storage.googleapis.com/aom-releases/|/libaom-([\d.]+)\.tar\.gz/|*
# bump: aom after ./hashupdate Dockerfile AOM $LATEST
# bump: aom link "CHANGELOG" https://aomedia.googlesource.com/aom/+/refs/tags/v$LATEST/CHANGELOG
ARG AOM_VERSION=3.15.3
ARG AOM_URL="https://storage.googleapis.com/aom-releases/libaom-$AOM_VERSION.tar.gz"
ARG AOM_FILE="aom.$AOM_VERSION.tar.gz"
ARG AOM_SHA256=12c01dc731ed7b5a999e28120b45bf58a002ba3435a4ba2cfbc1e084a27c9c04
RUN \
  curl -o $AOM_FILE $CURL_OPTS "$AOM_URL" && \
  echo "$AOM_SHA256  $AOM_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $AOM_FILE && cd libaom-* && \
  # tune=vmaf without vmaf-model-path falls back to the model built into libvmaf
  sed -i 's/^    vmaf_fatal_error("Failed to load VMAF model.");/    if (vmaf_model_load(vmaf_model, \&model_cfg, "vmaf_v0.6.1")) &/' aom_dsp/vmaf.c && \
  mkdir build_tmp && cd build_tmp && \
  cmake \
    $CMAKE_COMMON_FLAGS \
    -DENABLE_APPS=NO \
    -DENABLE_EXAMPLES=NO \
    -DENABLE_DOCS=NO \
    -DENABLE_TESTS=NO \
    -DENABLE_TOOLS=NO \
    -DCONFIG_TUNE_VMAF=1 \
    -DCONFIG_LIBYUV=0 \
    -DENABLE_NASM=ON \
    .. && \
  make -j$(nproc) install

# bump: libaribb24 /LIBARIBB24_VERSION=([\d.]+)/ https://github.com/nkoriyama/aribb24.git|*
# bump: libaribb24 after ./hashupdate Dockerfile LIBARIBB24 $LATEST
# bump: libaribb24 link "Release notes" https://github.com/nkoriyama/aribb24/releases/tag/$LATEST
ARG LIBARIBB24_VERSION=1.0.3
ARG LIBARIBB24_URL="https://github.com/nkoriyama/aribb24/archive/v$LIBARIBB24_VERSION.tar.gz"
ARG LIBARIBB24_FILE="libaribb24.$LIBARIBB24_VERSION.tar.gz"
ARG LIBARIBB24_SHA256=f61560738926e57f9173510389634d8c06cabedfa857db4b28fb7704707ff128
# decoder fixes of the open upstream pull requests 12, 13 and 17
ARG LIBARIBB24_PR12_URL="https://github.com/nkoriyama/aribb24/commit/a5bcc6d17c20e18bdeec295089cc0cdfac9d35c8.patch"
ARG LIBARIBB24_PR12_FILE="libaribb24.pr12.patch"
ARG LIBARIBB24_PR12_SHA256=9059639e9577b123ac4ab3b53771e947b791c42d07b0444cf90e82f563d6d261
ARG LIBARIBB24_PR13_URL="https://github.com/nkoriyama/aribb24/commit/facc51923d43f26dec09a9391566de7cba29f8db.patch"
ARG LIBARIBB24_PR13_FILE="libaribb24.pr13.patch"
ARG LIBARIBB24_PR13_SHA256=4812661f1c77ec06a5a12548f166ac8646d4c7c1574848a005f0578f3d8cfc7c
ARG LIBARIBB24_PR17_URL="https://github.com/nkoriyama/aribb24/commit/58a34b8fabf4d0e9e1984fb603a97f52fb934a09.patch"
ARG LIBARIBB24_PR17_FILE="libaribb24.pr17.patch"
ARG LIBARIBB24_PR17_SHA256=1a4fc77f677a6ff87d024e3a218186160b23620c84dbd791ec5c425de0a8e6c2
RUN \
  curl -o $LIBARIBB24_FILE $CURL_OPTS "$LIBARIBB24_URL" && \
  echo "$LIBARIBB24_SHA256  $LIBARIBB24_FILE" | sha256sum -c - && \
  curl -o $LIBARIBB24_PR12_FILE $CURL_OPTS "$LIBARIBB24_PR12_URL" && \
  echo "$LIBARIBB24_PR12_SHA256  $LIBARIBB24_PR12_FILE" | sha256sum -c - && \
  curl -o $LIBARIBB24_PR13_FILE $CURL_OPTS "$LIBARIBB24_PR13_URL" && \
  echo "$LIBARIBB24_PR13_SHA256  $LIBARIBB24_PR13_FILE" | sha256sum -c - && \
  curl -o $LIBARIBB24_PR17_FILE $CURL_OPTS "$LIBARIBB24_PR17_URL" && \
  echo "$LIBARIBB24_PR17_SHA256  $LIBARIBB24_PR17_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBARIBB24_FILE && cd aribb24-* && \
  for p in $LIBARIBB24_PR12_FILE $LIBARIBB24_PR13_FILE $LIBARIBB24_PR17_FILE; do patch -p1 < /$p || exit 1; done && \
  autoreconf -fiv && \
  ./configure \
    --enable-static \
    --disable-shared && \
  make -j$(nproc) && make install

# bump: chromaprint /CHROMAPRINT_VERSION=([\d.]+)/ https://github.com/acoustid/chromaprint.git|*
# bump: chromaprint after ./hashupdate Dockerfile CHROMAPRINT $LATEST
# bump: chromaprint link "NEWS" https://github.com/acoustid/chromaprint/blob/master/NEWS.txt
ARG CHROMAPRINT_VERSION=1.6.2
ARG CHROMAPRINT_URL="https://github.com/acoustid/chromaprint/releases/download/v$CHROMAPRINT_VERSION/chromaprint-$CHROMAPRINT_VERSION.tar.gz"
ARG CHROMAPRINT_FILE="chromaprint.$CHROMAPRINT_VERSION.tar.gz"
ARG CHROMAPRINT_SHA256=d54ada62c16b2db396d3251ec54fc7a58909c163131a1cfcf7fa6407dbc14360
RUN \
  curl -o $CHROMAPRINT_FILE $CURL_OPTS "$CHROMAPRINT_URL" && \
  echo "$CHROMAPRINT_SHA256  $CHROMAPRINT_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $CHROMAPRINT_FILE && cd chromaprint-* && \
  cmake -B build \
    $CMAKE_COMMON_FLAGS \
    -DBUILD_TESTS=OFF \
    -DFFT_LIB=fftw3 && \
  cmake --build build -j$(nproc) && \
  cmake --install build && \
  echo "Libs.private: -lfftw3 -lstdc++" >> /usr/local/lib/pkgconfig/libchromaprint.pc

# before libass, which uses it for unicode line breaking; alpine has no static build
# bump: libunibreak /LIBUNIBREAK_VERSION=([\d.]+)/ gitrefs:https://github.com/adah1972/libunibreak.git|re:#^refs/tags/libunibreak_(\d+)_(\d+)$#${1}.${2}#|*
# bump: libunibreak after sed -i -E "s#/libunibreak_[0-9_]+/#/libunibreak_$(echo $LATEST | tr . _)/#" Dockerfile && ./hashupdate Dockerfile LIBUNIBREAK $LATEST
# bump: libunibreak link "NEWS" https://github.com/adah1972/libunibreak/blob/master/NEWS
ARG LIBUNIBREAK_VERSION=8.0
ARG LIBUNIBREAK_URL="https://github.com/adah1972/libunibreak/releases/download/libunibreak_8_0/libunibreak-$LIBUNIBREAK_VERSION.tar.gz"
ARG LIBUNIBREAK_FILE="libunibreak.$LIBUNIBREAK_VERSION.tar.gz"
ARG LIBUNIBREAK_SHA256=9c4fad6e517338a098373acc9f35579ae2c325e6446666fb9ac2666ba15ceba4
RUN \
  curl -o $LIBUNIBREAK_FILE $CURL_OPTS "$LIBUNIBREAK_URL" && \
  echo "$LIBUNIBREAK_SHA256  $LIBUNIBREAK_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBUNIBREAK_FILE && cd libunibreak-* && \
  ./configure \
    --disable-shared \
    --enable-static && \
  make -j$(nproc) install

# bump: libass /LIBASS_VERSION=([\d.]+)/ https://github.com/libass/libass.git|*
# bump: libass after ./hashupdate Dockerfile LIBASS $LATEST
# bump: libass link "Release notes" https://github.com/libass/libass/releases/tag/$LATEST
ARG LIBASS_VERSION=0.17.5
ARG LIBASS_URL="https://github.com/libass/libass/releases/download/$LIBASS_VERSION/libass-$LIBASS_VERSION.tar.xz"
ARG LIBASS_FILE="libass.$LIBASS_VERSION.tar.xz"
ARG LIBASS_SHA256=2dca25c0e0c837ddf00b52011b3f82cac1e4ddd3ad018227806b0c2288864acc
RUN \
  curl -o $LIBASS_FILE $CURL_OPTS "$LIBASS_URL" && \
  echo "$LIBASS_SHA256  $LIBASS_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBASS_FILE && cd libass-* && \
  ./configure \
    --enable-libunibreak \
    --disable-shared \
    --enable-static && \
  make -j$(nproc) && make install

# bump: libudfread /LIBUDFREAD_VERSION=([\d.]+)/ fetch:https://download.videolan.org/pub/videolan/libudfread/|/libudfread-([\d.]+)\.tar\.xz/|*
# bump: libudfread after ./hashupdate Dockerfile LIBUDFREAD $LATEST
# bump: libudfread link "Source diff $CURRENT..$LATEST" https://code.videolan.org/videolan/libudfread/-/compare/$CURRENT...$LATEST
ARG LIBUDFREAD_VERSION=1.2.0
ARG LIBUDFREAD_URL="https://download.videolan.org/pub/videolan/libudfread/libudfread-$LIBUDFREAD_VERSION.tar.xz"
ARG LIBUDFREAD_FILE="libudfread.$LIBUDFREAD_VERSION.tar.xz"
ARG LIBUDFREAD_SHA256=bb477cbd4cfbfc7787d9d05b71ee5e70430f5cfebf1297497f7e83547958050f
RUN \
  curl -o $LIBUDFREAD_FILE $CURL_OPTS "$LIBUDFREAD_URL" && \
  echo "$LIBUDFREAD_SHA256  $LIBUDFREAD_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBUDFREAD_FILE && cd libudfread-* && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static && \
  ninja -j$(nproc) -vC build install

# bump: libbluray /LIBBLURAY_VERSION=([\d.]+)/ fetch:https://download.videolan.org/pub/videolan/libbluray/last/|/libbluray-([\d.]+)\.tar\.xz/
# bump: libbluray after ./hashupdate Dockerfile LIBBLURAY $LATEST
# bump: libbluray link "ChangeLog" https://code.videolan.org/videolan/libbluray/-/blob/master/ChangeLog
ARG LIBBLURAY_VERSION=1.5.0
ARG LIBBLURAY_URL="https://download.videolan.org/pub/videolan/libbluray/$LIBBLURAY_VERSION/libbluray-$LIBBLURAY_VERSION.tar.xz"
ARG LIBBLURAY_FILE="libbluray.$LIBBLURAY_VERSION.tar.xz"
ARG LIBBLURAY_SHA256=f676408e91a5d321abf8b8d4dfdae36205c297dab5c54c3ec519639025f474a2
RUN \
  curl -o $LIBBLURAY_FILE $CURL_OPTS "$LIBBLURAY_URL" && \
  echo "$LIBBLURAY_SHA256  $LIBBLURAY_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBBLURAY_FILE && cd libbluray-* && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Denable_tools=false \
    -Dfreetype=disabled && \
  ninja -j$(nproc) -vC build install

# bump: libdvdcss /LIBDVDCSS_VERSION=([\d.]+)/ fetch:https://download.videolan.org/pub/videolan/libdvdcss/last/|/libdvdcss-([\d.]+)\.tar\.xz/
# bump: libdvdcss after ./hashupdate Dockerfile LIBDVDCSS $LATEST
# bump: libdvdcss link "NEWS" https://code.videolan.org/videolan/libdvdcss/-/blob/master/NEWS
ARG LIBDVDCSS_VERSION=1.6.0
ARG LIBDVDCSS_URL="https://download.videolan.org/pub/videolan/libdvdcss/$LIBDVDCSS_VERSION/libdvdcss-$LIBDVDCSS_VERSION.tar.xz"
ARG LIBDVDCSS_FILE="libdvdcss.$LIBDVDCSS_VERSION.tar.xz"
ARG LIBDVDCSS_SHA256=7ea556c846b7bfc32d47b41cae56d1863a6b6d5f706bb162778d6f298490977c
ARG ENABLE_LIBDVDCSS=
RUN \
  if [[ -n "$ENABLE_LIBDVDCSS" ]]; then \
  curl -o $LIBDVDCSS_FILE $CURL_OPTS "$LIBDVDCSS_URL" && \
  echo "$LIBDVDCSS_SHA256  $LIBDVDCSS_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBDVDCSS_FILE && cd libdvdcss-* && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static && \
  ninja -j$(nproc) -vC build install; \
  fi

# bump: libdvdread /LIBDVDREAD_VERSION=([\d.]+)/ fetch:https://download.videolan.org/pub/videolan/libdvdread/last/|/libdvdread-([\d.]+)\.tar\.xz/
# bump: libdvdread after ./hashupdate Dockerfile LIBDVDREAD $LATEST
# bump: libdvdread link "NEWS" https://code.videolan.org/videolan/libdvdread/-/blob/master/NEWS
ARG LIBDVDREAD_VERSION=7.1.1
ARG LIBDVDREAD_URL="https://download.videolan.org/pub/videolan/libdvdread/$LIBDVDREAD_VERSION/libdvdread-$LIBDVDREAD_VERSION.tar.xz"
ARG LIBDVDREAD_FILE="libdvdread.$LIBDVDREAD_VERSION.tar.xz"
ARG LIBDVDREAD_SHA256=a0d47876548bec806774bbf8dbf20bb19ba139464383156b32eb8e59915b90a9
# without libdvdcss linked in, libdvdread tries to dlopen it, which a static binary cannot
RUN \
  curl -o $LIBDVDREAD_FILE $CURL_OPTS "$LIBDVDREAD_URL" && \
  echo "$LIBDVDREAD_SHA256  $LIBDVDREAD_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBDVDREAD_FILE && cd libdvdread-* && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static \
    -Dlibdvdcss=$(if [[ -n "$ENABLE_LIBDVDCSS" ]]; then echo enabled; else echo disabled; fi) && \
  ninja -j$(nproc) -vC build install && \
# musl has off64_t of the public headers only if this is defined before the first sys/types.h
  sed -i 's/^Cflags: .*/& -D_LARGEFILE64_SOURCE/' /usr/local/lib/pkgconfig/dvdread.pc

# bump: libdvdnav /LIBDVDNAV_VERSION=([\d.]+)/ fetch:https://download.videolan.org/pub/videolan/libdvdnav/last/|/libdvdnav-([\d.]+)\.tar\.xz/
# bump: libdvdnav after ./hashupdate Dockerfile LIBDVDNAV $LATEST
# bump: libdvdnav link "ChangeLog" https://code.videolan.org/videolan/libdvdnav/-/blob/master/ChangeLog
ARG LIBDVDNAV_VERSION=7.0.0
ARG LIBDVDNAV_URL="https://download.videolan.org/pub/videolan/libdvdnav/$LIBDVDNAV_VERSION/libdvdnav-$LIBDVDNAV_VERSION.tar.xz"
ARG LIBDVDNAV_FILE="libdvdnav.$LIBDVDNAV_VERSION.tar.xz"
ARG LIBDVDNAV_SHA256=a2a18f5ad36d133c74bf9106b6445806fa253b09141a46392550394b647b221e
RUN \
  curl -o $LIBDVDNAV_FILE $CURL_OPTS "$LIBDVDNAV_URL" && \
  echo "$LIBDVDNAV_SHA256  $LIBDVDNAV_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBDVDNAV_FILE && cd libdvdnav-* && \
  meson setup build \
    -Dbuildtype=release \
    -Ddefault_library=static && \
  ninja -j$(nproc) -vC build install

# bump: davs2 /DAVS2_VERSION=([\d.]+)/ https://github.com/pkuvcl/davs2.git|^1
# bump: davs2 after ./hashupdate Dockerfile DAVS2 $LATEST
# bump: davs2 link "Release" https://github.com/pkuvcl/davs2/releases/tag/$LATEST
# bump: davs2 link "Source diff $CURRENT..$LATEST" https://github.com/pkuvcl/davs2/compare/v$CURRENT..v$LATEST
ARG DAVS2_VERSION=1.7
ARG DAVS2_URL="https://github.com/pkuvcl/davs2/archive/refs/tags/$DAVS2_VERSION.tar.gz"
ARG DAVS2_FILE="davs2.$DAVS2_VERSION.tar.gz"
ARG DAVS2_SHA256=b697d0b376a1c7f7eda3a4cc6d29707c8154c4774358303653f0a9727f923cc8
RUN \
  curl -o $DAVS2_FILE $CURL_OPTS "$DAVS2_URL" && \
  echo "$DAVS2_SHA256  $DAVS2_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $DAVS2_FILE && cd davs2-*/build/linux && \
  # the source has assembler for x86 only
  ./configure \
    $([ "$(arch)" = x86_64 ] || echo --disable-asm) \
    --enable-pic \
    --enable-strip \
    --disable-cli && \
  make -j$(nproc) install

# bump: fdk-aac /FDK_AAC_VERSION=([\d.]+)/ https://github.com/mstorsjo/fdk-aac.git|*
# bump: fdk-aac after ./hashupdate Dockerfile FDK_AAC $LATEST
# bump: fdk-aac link "ChangeLog" https://github.com/mstorsjo/fdk-aac/blob/master/ChangeLog
# bump: fdk-aac link "Source diff $CURRENT..$LATEST" https://github.com/mstorsjo/fdk-aac/compare/v$CURRENT..v$LATEST
ARG FDK_AAC_VERSION=3.0.0
ARG FDK_AAC_URL="https://github.com/mstorsjo/fdk-aac/archive/v$FDK_AAC_VERSION.tar.gz"
ARG FDK_AAC_FILE="fdk-aac.$FDK_AAC_VERSION.tar.gz"
ARG FDK_AAC_SHA256=8538ea8f0f9915e460c106a13e1866a9e13c7ee48c1b67d0b2cf7b4e8159bd1a
ARG ENABLE_FDKAAC=
RUN \
  if [[ -n "$ENABLE_FDKAAC" ]]; then \
  curl -o $FDK_AAC_FILE $CURL_OPTS "$FDK_AAC_URL" && \
  echo "$FDK_AAC_SHA256  $FDK_AAC_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $FDK_AAC_FILE && cd fdk-aac-* && \
  ./autogen.sh && \
  ./configure \
    --disable-shared \
    --enable-static && \
  make -j$(nproc) install; \
  fi

# bump: libgme /LIBGME_VERSION=([\d.]+)/ https://github.com/libgme/game-music-emu.git|*
# bump: libgme after ./hashupdate Dockerfile LIBGME $LATEST
# bump: libgme link "Source diff $CURRENT..$LATEST" https://github.com/libgme/game-music-emu/compare/$CURRENT..$LATEST
ARG LIBGME_VERSION=0.6.6
ARG LIBGME_URL="https://github.com/libgme/game-music-emu/archive/refs/tags/$LIBGME_VERSION.tar.gz"
ARG LIBGME_FILE="libgme.$LIBGME_VERSION.tar.gz"
ARG LIBGME_SHA256=26cc300d0259b694fa228502a51e5cda9c9897d6a82389fb93ce7a261511708d
RUN \
  curl -o $LIBGME_FILE $CURL_OPTS "$LIBGME_URL" && \
  echo "$LIBGME_SHA256  $LIBGME_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBGME_FILE && cd game-music-emu-* && \
  mkdir build && cd build && \
  cmake \
    $CMAKE_COMMON_FLAGS \
    -DENABLE_UBSAN=OFF \
    .. && \
  make -j$(nproc) install

# bump: libgsm /LIBGSM_VERSION=([\d.]+)/ fetch:https://www.quut.com/gsm/|/gsm-([\d.]+)\.tar\.gz/
# bump: libgsm after ./hashupdate Dockerfile LIBGSM $LATEST
# bump: libgsm link "Homepage" https://www.quut.com/gsm/
ARG LIBGSM_VERSION=1.0.24
ARG LIBGSM_URL="https://www.quut.com/gsm/gsm-$LIBGSM_VERSION.tar.gz"
ARG LIBGSM_FILE="libgsm.$LIBGSM_VERSION.tar.gz"
ARG LIBGSM_SHA256=a3c40c6471928383f4abfcb2e8f24012a1f562be2f17b8d672145d5986681a92
RUN \
  curl -o $LIBGSM_FILE $CURL_OPTS "$LIBGSM_URL" && \
  echo "$LIBGSM_SHA256  $LIBGSM_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBGSM_FILE && cd gsm-* && \
  make -j$(nproc) lib/libgsm.a CCFLAGS="-c ${CFLAGS} -DNDEBUG" && \
  mkdir -p /usr/local/include/gsm && \
  cp inc/gsm.h /usr/local/include/gsm && \
  cp lib/libgsm.a /usr/local/lib

# bump: kvazaar /KVAZAAR_VERSION=([\d.]+)/ https://github.com/ultravideo/kvazaar.git|^2
# bump: kvazaar after ./hashupdate Dockerfile KVAZAAR $LATEST
# bump: kvazaar link "Release notes" https://github.com/ultravideo/kvazaar/releases/tag/v$LATEST
ARG KVAZAAR_VERSION=2.3.2
ARG KVAZAAR_URL="https://github.com/ultravideo/kvazaar/archive/v$KVAZAAR_VERSION.tar.gz"
ARG KVAZAAR_FILE="kvazaar.$KVAZAAR_VERSION.tar.gz"
ARG KVAZAAR_SHA256=ddd0038696631ca5368d8e40efee36d2bbb805854b9b1dda8b12ea9b397ea951
RUN \
  curl -o $KVAZAAR_FILE $CURL_OPTS "$KVAZAAR_URL" && \
  echo "$KVAZAAR_SHA256  $KVAZAAR_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $KVAZAAR_FILE && cd kvazaar-* && \
  ./autogen.sh && \
  ./configure \
    --disable-shared \
    --enable-static && \
  make -j$(nproc) install

# bump: libmodplug /LIBMODPLUG_VERSION=([\d.]+)/ fetch:https://sourceforge.net/projects/modplug-xmms/files/|/libmodplug-([\d.]+).tar.gz/
# bump: libmodplug after ./hashupdate Dockerfile LIBMODPLUG $LATEST
# bump: libmodplug link "NEWS" https://sourceforge.net/p/modplug-xmms/git/ci/master/tree/libmodplug/NEWS
ARG LIBMODPLUG_VERSION=0.8.9.2
ARG LIBMODPLUG_URL="https://downloads.sourceforge.net/project/modplug-xmms/libmodplug/$LIBMODPLUG_VERSION/libmodplug-$LIBMODPLUG_VERSION.tar.gz"
ARG LIBMODPLUG_FILE="libmodplug.$LIBMODPLUG_VERSION.tar.gz"
ARG LIBMODPLUG_SHA256=e4d9cb46da78a639d6eadb4ff3ab955f68c3099579b5310af64b37091e28957e
RUN \
  curl -o $LIBMODPLUG_FILE $CURL_OPTS "$LIBMODPLUG_URL" && \
  echo "$LIBMODPLUG_SHA256  $LIBMODPLUG_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBMODPLUG_FILE && cd libmodplug-* && \
  ./configure \
    --disable-shared \
    --enable-static && \
  make -j$(nproc) install

# bump: mp3lame /MP3LAME_VERSION=([\d.]+)/ svn:http://svn.code.sf.net/p/lame/svn|/^RELEASE__(.*)$/|/_/./|*
# bump: mp3lame after ./hashupdate Dockerfile MP3LAME $LATEST
# bump: mp3lame link "ChangeLog" http://svn.code.sf.net/p/lame/svn/trunk/lame/ChangeLog
ARG MP3LAME_VERSION=4.0
ARG MP3LAME_URL="https://downloads.sourceforge.net/project/lame/lame/$MP3LAME_VERSION/lame-$MP3LAME_VERSION.tar.gz"
ARG MP3LAME_FILE="mp3lame.$MP3LAME_VERSION.tar.gz"
ARG MP3LAME_SHA256=3df5124d5ad3a98312ffd7ba6a9b36230e4f8a3e66d3ce0f425e336c32d216eb
RUN \
  curl -o $MP3LAME_FILE $CURL_OPTS "$MP3LAME_URL" && \
  echo "$MP3LAME_SHA256  $MP3LAME_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $MP3LAME_FILE && cd lame-* && \
  ./configure \
    --disable-shared \
    --enable-static \
    --enable-nasm \
    --disable-gtktest \
    --disable-cpml \
    --disable-decoder \
    --disable-frontend && \
  make -j$(nproc) install

# bump: lcms2 /LCMS2_VERSION=([\d.]+)/ https://github.com/mm2/Little-CMS.git|^2
# bump: lcms2 after ./hashupdate Dockerfile LCMS2 $LATEST
# bump: lcms2 link "Release" https://github.com/mm2/Little-CMS/releases/tag/lcms$LATEST
ARG LCMS2_VERSION=2.20
ARG LCMS2_URL="https://github.com/mm2/Little-CMS/releases/download/lcms$LCMS2_VERSION/lcms2-$LCMS2_VERSION.tar.gz"
ARG LCMS2_FILE="lcms2.$LCMS2_VERSION.tar.gz"
ARG LCMS2_SHA256=18ff5504fa9cc8a2b1f3591180d90ead16c8a2ea78e530523b46eab70e1ca6b9
RUN \
  curl -o $LCMS2_FILE $CURL_OPTS "$LCMS2_URL" && \
  echo "$LCMS2_SHA256  $LCMS2_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LCMS2_FILE && cd lcms2-* && \
  ./autogen.sh && \
  ./configure \
    --enable-static \
    --without-jpeg \
    --without-tiff \
    --disable-shared && \
  make -j$(nproc) install

# bump: libmysofa /LIBMYSOFA_VERSION=([\d.]+)/ https://github.com/hoene/libmysofa.git|^1
# bump: libmysofa after ./hashupdate Dockerfile LIBMYSOFA $LATEST
# bump: libmysofa link "Release" https://github.com/hoene/libmysofa/releases/tag/v$LATEST
# bump: libmysofa link "Source diff $CURRENT..$LATEST" https://github.com/hoene/libmysofa/compare/v$CURRENT..v$LATEST
ARG LIBMYSOFA_VERSION=1.3.5
ARG LIBMYSOFA_URL="https://github.com/hoene/libmysofa/archive/refs/tags/v$LIBMYSOFA_VERSION.tar.gz"
ARG LIBMYSOFA_FILE="libmysofa.$LIBMYSOFA_VERSION.tar.gz"
ARG LIBMYSOFA_SHA256=f29508c335c83d8703f943ffc9ca783ac39aca84e851357f13a55af0f8143137
RUN \
  curl -o $LIBMYSOFA_FILE $CURL_OPTS "$LIBMYSOFA_URL" && \
  echo "$LIBMYSOFA_SHA256  $LIBMYSOFA_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBMYSOFA_FILE && cd libmysofa-*/build && \
  cmake \
    $CMAKE_COMMON_FLAGS \
    -DBUILD_TESTS=OFF \
    .. && \
  make -j$(nproc) install

# openapv tags have four parts, which the semver filter drops, so compare the fourth as prerelease
# bump: openapv /OPENAPV_VERSION=([\d.]+)/ https://github.com/AcademySoftwareFoundation/openapv.git|re:/^(\d+\.\d+\.\d+)\.(\d+)$/${1}-${2}/|>=0.0.0-0|re:/-/./
# bump: openapv after ./hashupdate Dockerfile OPENAPV $LATEST
# bump: openapv link "Release notes" https://github.com/AcademySoftwareFoundation/openapv/releases/tag/v$LATEST
ARG OPENAPV_VERSION=1.1.3.0
ARG OPENAPV_URL="https://github.com/AcademySoftwareFoundation/openapv/archive/refs/tags/v$OPENAPV_VERSION.tar.gz"
ARG OPENAPV_FILE="openapv.$OPENAPV_VERSION.tar.gz"
ARG OPENAPV_SHA256=38f841ce44e80c40b682a5323b4f3ebc6e339b6071965bc1c705a17d46ab2fc8
RUN \
  curl -o $OPENAPV_FILE $CURL_OPTS "$OPENAPV_URL" && \
  echo "$OPENAPV_SHA256  $OPENAPV_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $OPENAPV_FILE && cd openapv-* && \
  cmake -B build \
    $CMAKE_COMMON_FLAGS \
    -DOAPV_BUILD_APPS=OFF \
    -DOAPV_BUILD_SHARED_LIB=OFF && \
  cmake --build build -j$(nproc) && \
  cmake --install build

# bump: opencoreamr /OPENCOREAMR_VERSION=([\d.]+)/ fetch:https://sourceforge.net/projects/opencore-amr/files/opencore-amr/|/opencore-amr-([\d.]+).tar.gz/
# bump: opencoreamr after ./hashupdate Dockerfile OPENCOREAMR $LATEST
# bump: opencoreamr link "ChangeLog" https://sourceforge.net/p/opencore-amr/code/ci/master/tree/ChangeLog
ARG OPENCOREAMR_VERSION=0.1.6
ARG OPENCOREAMR_URL="https://downloads.sourceforge.net/project/opencore-amr/opencore-amr/opencore-amr-$OPENCOREAMR_VERSION.tar.gz"
ARG OPENCOREAMR_FILE="opencoreamr.$OPENCOREAMR_VERSION.tar.gz"
ARG OPENCOREAMR_SHA256=483eb4061088e2b34b358e47540b5d495a96cd468e361050fae615b1809dc4a1
RUN \
  curl -o $OPENCOREAMR_FILE $CURL_OPTS "$OPENCOREAMR_URL" && \
  echo "$OPENCOREAMR_SHA256  $OPENCOREAMR_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $OPENCOREAMR_FILE && cd opencore-amr-* && \
  ./configure \
    --enable-static \
    --disable-shared && \
  make -j$(nproc) install

# bump: openjpeg /OPENJPEG_VERSION=([\d.]+)/ https://github.com/uclouvain/openjpeg.git|*
# bump: openjpeg after ./hashupdate Dockerfile OPENJPEG $LATEST
# bump: openjpeg link "CHANGELOG" https://github.com/uclouvain/openjpeg/blob/master/CHANGELOG.md
ARG OPENJPEG_VERSION=2.5.4
ARG OPENJPEG_URL="https://github.com/uclouvain/openjpeg/archive/v$OPENJPEG_VERSION.tar.gz"
ARG OPENJPEG_FILE="openjpeg.$OPENJPEG_VERSION.tar.gz"
ARG OPENJPEG_SHA256=a695fbe19c0165f295a8531b1e4e855cd94d0875d2f88ec4b61080677e27188a
RUN \
  curl -o $OPENJPEG_FILE $CURL_OPTS "$OPENJPEG_URL" && \
  echo "$OPENJPEG_SHA256  $OPENJPEG_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $OPENJPEG_FILE && cd openjpeg-* && \
  mkdir build && cd build && \
  cmake \
    $CMAKE_COMMON_FLAGS \
    -DBUILD_CODEC=OFF \
    -DWITH_ASTYLE=OFF \
    -DBUILD_TESTING=OFF \
    .. && \
  make -j$(nproc) install

# bump: opus /OPUS_VERSION=([\d.]+)/ https://github.com/xiph/opus.git|^1
# bump: opus after ./hashupdate Dockerfile OPUS $LATEST
# bump: opus link "Release notes" https://github.com/xiph/opus/releases/tag/v$LATEST
# bump: opus link "Source diff $CURRENT..$LATEST" https://github.com/xiph/opus/compare/v$CURRENT..v$LATEST
ARG OPUS_VERSION=1.6.1
ARG OPUS_URL="https://downloads.xiph.org/releases/opus/opus-$OPUS_VERSION.tar.gz"
ARG OPUS_FILE="opus.$OPUS_VERSION.tar.gz"
ARG OPUS_SHA256=6ffcb593207be92584df15b32466ed64bbec99109f007c82205f0194572411a1
RUN \
  curl -o $OPUS_FILE $CURL_OPTS "$OPUS_URL" && \
  echo "$OPUS_SHA256  $OPUS_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $OPUS_FILE && cd opus-* && \
  ./configure \
    --disable-shared \
    --enable-static \
    --disable-extra-programs \
    --disable-doc && \
  make -j$(nproc) install

# bump: librabbitmq /LIBRABBITMQ_VERSION=([\d.]+)/ https://github.com/alanxz/rabbitmq-c.git|*
# bump: librabbitmq after ./hashupdate Dockerfile LIBRABBITMQ $LATEST
# bump: librabbitmq link "ChangeLog" https://github.com/alanxz/rabbitmq-c/blob/master/ChangeLog.md
ARG LIBRABBITMQ_VERSION=0.18.1
ARG LIBRABBITMQ_URL="https://github.com/alanxz/rabbitmq-c/archive/refs/tags/v$LIBRABBITMQ_VERSION.tar.gz"
ARG LIBRABBITMQ_FILE="librabbitmq.$LIBRABBITMQ_VERSION.tar.gz"
ARG LIBRABBITMQ_SHA256=0779bd4f00175ff2f722f9dc43b542bea3bc606ed079e7099fa8a18627c2ddc9
RUN \
  curl -o $LIBRABBITMQ_FILE $CURL_OPTS "$LIBRABBITMQ_URL" && \
  echo "$LIBRABBITMQ_SHA256  $LIBRABBITMQ_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBRABBITMQ_FILE && cd rabbitmq-c-* && \
  mkdir build && cd build && \
  cmake \
    -DBUILD_EXAMPLES=OFF \
    -DBUILD_STATIC_LIBS=ON \
    -DCMAKE_INSTALL_PREFIX=/usr/local \
    $CMAKE_COMMON_FLAGS \
    -DBUILD_TESTING=OFF \
    -DENABLE_SSL_SUPPORT=OFF \
    -DBUILD_TOOLS=OFF \
    -DBUILD_TOOLS_DOCS=OFF \
    -DRUN_SYSTEM_TESTS=OFF \
    .. && \
  make -j$(nproc) install

# bump: rav1e /RAV1E_VERSION=([\d.]+)/ https://github.com/xiph/rav1e.git|/\d+\./|*
# bump: rav1e after ./hashupdate Dockerfile RAV1E $LATEST
# bump: rav1e link "Release notes" https://github.com/xiph/rav1e/releases/tag/v$LATEST
ARG RAV1E_VERSION=0.8.1
ARG RAV1E_URL="https://github.com/xiph/rav1e/archive/v$RAV1E_VERSION.tar.gz"
ARG RAV1E_FILE="rav1e.$RAV1E_VERSION.tar.gz"
ARG RAV1E_SHA256=06d1523955fb6ed9cf9992eace772121067cca7e8926988a1ee16492febbe01e
RUN \
  curl -o $RAV1E_FILE $CURL_OPTS "$RAV1E_URL" && \
  echo "$RAV1E_SHA256  $RAV1E_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $RAV1E_FILE && cd rav1e-* && \
  RUSTFLAGS="-C target-feature=+crt-static" \
  CARGO_PROFILE_RELEASE_LTO=false \
  CARGO_PROFILE_RELEASE_DEBUG=false \
  cargo cinstall --release --locked \
    --library-type staticlib \
    --no-default-features \
    --features asm,threading,git_version,capi

# bump: librtmp /LIBRTMP_COMMIT=([[:xdigit:]]+)/ gitrefs:https://git.ffmpeg.org/rtmpdump.git|re:#^refs/heads/master$#|@commit
# bump: librtmp link "Commit diff $CURRENT..$LATEST" https://git.ffmpeg.org/gitweb/rtmpdump.git/commitdiff/$LATEST?ds=sidebyside
ARG LIBRTMP_URL="git://git.ffmpeg.org/rtmpdump.git"
ARG LIBRTMP_COMMIT=138fdb258d9fc26f1843fd1b891180416c9dc575
RUN \
  git clone "$LIBRTMP_URL" && cd rtmpdump && \
  git checkout --recurse-submodules $LIBRTMP_COMMIT && \
  make SYS=posix SHARED=off XCFLAGS="$CFLAGS" OPT= -j$(nproc) install

# bump: rubberband /RUBBERBAND_VERSION=([\d.]+)/ https://github.com/breakfastquay/rubberband.git|*
# bump: rubberband after ./hashupdate Dockerfile RUBBERBAND $LATEST
# bump: rubberband link "CHANGELOG" https://github.com/breakfastquay/rubberband/blob/default/CHANGELOG
# bump: rubberband link "Source diff $CURRENT..$LATEST" https://github.com/breakfastquay/rubberband/compare/$CURRENT..$LATEST
ARG RUBBERBAND_VERSION=4.0.0
ARG RUBBERBAND_URL="https://breakfastquay.com/files/releases/rubberband-$RUBBERBAND_VERSION.tar.bz2"
ARG RUBBERBAND_FILE="rubberband.$RUBBERBAND_VERSION.tar.bz2"
ARG RUBBERBAND_SHA256=af050313ee63bc18b35b2e064e5dce05b276aaf6d1aa2b8a82ced1fe2f8028e9
RUN \
  curl -o $RUBBERBAND_FILE $CURL_OPTS "$RUBBERBAND_URL" && \
  echo "$RUBBERBAND_SHA256  $RUBBERBAND_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $RUBBERBAND_FILE && cd rubberband-* && \
  meson setup build \
    -Ddefault_library=static \
    -Dfft=fftw \
    -Dresampler=libsamplerate && \
  ninja -j$(nproc) -vC build install

# bump: libshine /LIBSHINE_VERSION=([\d.]+)/ https://github.com/toots/shine.git|*
# bump: libshine after ./hashupdate Dockerfile LIBSHINE $LATEST
# bump: libshine link "CHANGELOG" https://github.com/toots/shine/blob/master/ChangeLog
# bump: libshine link "Source diff $CURRENT..$LATEST" https://github.com/toots/shine/compare/$CURRENT..$LATEST
ARG LIBSHINE_VERSION=4.0.0
ARG LIBSHINE_URL="https://github.com/toots/shine/releases/download/$LIBSHINE_VERSION/shine-$LIBSHINE_VERSION.tar.gz"
ARG LIBSHINE_FILE="libshine.$LIBSHINE_VERSION.tar.gz"
ARG LIBSHINE_SHA256=e6551d582b655dd44cf4f70f0a6166851bc405b8db213d90353d04e7a798ab75
RUN \
  curl -o $LIBSHINE_FILE $CURL_OPTS "$LIBSHINE_URL" && \
  echo "$LIBSHINE_SHA256  $LIBSHINE_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBSHINE_FILE && cd shine-* && \
  ./configure \
    --with-pic \
    --enable-static \
    --disable-shared \
    --disable-fast-install && \
  make -j$(nproc) install

# bump: speex /SPEEX_VERSION=([\d.]+)/ https://github.com/xiph/speex.git|*
# bump: speex after ./hashupdate Dockerfile SPEEX $LATEST
# bump: speex link "ChangeLog" https://github.com/xiph/speex//blob/master/ChangeLog
# bump: speex link "Source diff $CURRENT..$LATEST" https://github.com/xiph/speex/compare/$CURRENT..$LATEST
ARG SPEEX_VERSION=1.2.1
ARG SPEEX_URL="https://github.com/xiph/speex/archive/Speex-$SPEEX_VERSION.tar.gz"
ARG SPEEX_FILE="speex.$SPEEX_VERSION.tar.gz"
ARG SPEEX_SHA256=beaf2642e81a822eaade4d9ebf92e1678f301abfc74a29159c4e721ee70fdce0
RUN \
  curl -o $SPEEX_FILE $CURL_OPTS "$SPEEX_URL" && \
  echo "$SPEEX_SHA256  $SPEEX_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $SPEEX_FILE && cd speex-Speex-* && \
  ./autogen.sh && \
  ./configure \
    --disable-shared \
    --enable-static && \
  make -j$(nproc) install

# bump: srt /SRT_VERSION=([\d.]+)/ https://github.com/Haivision/srt.git|^1
# bump: srt after ./hashupdate Dockerfile SRT $LATEST
# bump: srt link "Release notes" https://github.com/Haivision/srt/releases/tag/v$LATEST
ARG SRT_VERSION=1.5.7
ARG SRT_URL="https://github.com/Haivision/srt/archive/v$SRT_VERSION.tar.gz"
ARG SRT_FILE="srt.$SRT_VERSION.tar.gz"
ARG SRT_SHA256=017cd1e437ef2073a4dd10ddf7b55e86bc3d6ebac0393d13bd22f6a57055d32b
RUN \
  curl -o $SRT_FILE $CURL_OPTS "$SRT_URL" && \
  echo "$SRT_SHA256  $SRT_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $SRT_FILE && cd srt-* && \
  mkdir build && cd build && \
  cmake \
    $CMAKE_COMMON_FLAGS \
    -DENABLE_SHARED=OFF \
    -DENABLE_APPS=OFF \
    -DENABLE_CXX11=ON \
    -DUSE_STATIC_LIBSTDCXX=ON \
    -DSRT_USE_OPENSSL_STATIC_LIBS=ON \
    -DENABLE_LOGGING=OFF \
    -DCMAKE_INSTALL_INCLUDEDIR=include \
    -DCMAKE_INSTALL_BINDIR=bin \
    .. && \
  make -j$(nproc) && make install

# bump: libssh /LIBSSH_VERSION=([\d.]+)/ https://gitlab.com/libssh/libssh-mirror.git|*
# bump: libssh after ./hashupdate Dockerfile LIBSSH $LATEST
# bump: libssh link "Source diff $CURRENT..$LATEST" https://gitlab.com/libssh/libssh-mirror/-/compare/libssh-$CURRENT...libssh-$LATEST
# bump: libssh link "Release notes" https://gitlab.com/libssh/libssh-mirror/-/tags/libssh-$LATEST
ARG LIBSSH_VERSION=0.12.2
ARG LIBSSH_URL="https://gitlab.com/libssh/libssh-mirror/-/archive/libssh-$LIBSSH_VERSION/libssh-mirror-libssh-$LIBSSH_VERSION.tar.bz2"
ARG LIBSSH_FILE="libssh.$LIBSSH_VERSION.tar.bz2"
ARG LIBSSH_SHA256=dc41a518492de4797db0ba226f94c8552c5c8fddd764fd98b58043f757adf3de
# libssh.pc lists its openssl and zlib dependencies only with gssapi
RUN \
  curl -o $LIBSSH_FILE $CURL_OPTS "$LIBSSH_URL" && \
  echo "$LIBSSH_SHA256  $LIBSSH_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBSSH_FILE && cd libssh-* && \
  mkdir build && cd build && \
  echo 'Requires.private: libssl libcrypto zlib' >> ../libssh.pc.cmake && \
  cmake \
    $CMAKE_COMMON_FLAGS \
    -DWITH_GSSAPI=OFF \
    -DWITH_BLOWFISH_CIPHER=ON \
    -DWITH_SFTP=ON \
    -DWITH_SERVER=OFF \
    -DWITH_ZLIB=ON \
    -DWITH_PCAP=OFF \
    -DWITH_DEBUG_CRYPTO=OFF \
    -DWITH_DEBUG_PACKET=OFF \
    -DWITH_DEBUG_CALLTRACE=OFF \
    -DUNIT_TESTING=OFF \
    -DCLIENT_TESTING=OFF \
    -DSERVER_TESTING=OFF \
    -DWITH_EXAMPLES=OFF \
    -DWITH_INTERNAL_DOC=OFF \
    .. && \
  make -j$(nproc) install

# alpine's ngtcp2 only has the gnutls crypto backend, curl's HTTP/3 needs the openssl one
# bump: ngtcp2 /NGTCP2_VERSION=([\d.]+)/ https://github.com/ngtcp2/ngtcp2.git|*
# bump: ngtcp2 after ./hashupdate Dockerfile NGTCP2 $LATEST
# bump: ngtcp2 link "Release notes" https://github.com/ngtcp2/ngtcp2/releases/tag/v$LATEST
ARG NGTCP2_VERSION=1.26.0
ARG NGTCP2_URL="https://github.com/ngtcp2/ngtcp2/releases/download/v$NGTCP2_VERSION/ngtcp2-$NGTCP2_VERSION.tar.xz"
ARG NGTCP2_FILE="ngtcp2.$NGTCP2_VERSION.tar.xz"
ARG NGTCP2_SHA256=7804aa0fa1c39942ba322a90805824c37231f7675b08d0c3cc4332858a7b085e
RUN \
  curl -o $NGTCP2_FILE $CURL_OPTS "$NGTCP2_URL" && \
  echo "$NGTCP2_SHA256  $NGTCP2_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $NGTCP2_FILE && cd ngtcp2-* && \
  ./configure \
    --disable-shared \
    --enable-static \
    --enable-lib-only \
    --with-openssl && \
  make -j$(nproc) install

# bump: libcurl /LIBCURL_VERSION=([\d.]+)/ gitrefs:https://github.com/curl/curl.git|re:#^refs/tags/curl-(\d+)_(\d+)_(\d+)$#${1}.${2}.${3}#|*
# bump: libcurl after ./hashupdate Dockerfile LIBCURL $LATEST
# bump: libcurl link "Changelog" https://curl.se/ch/$LATEST.html
ARG LIBCURL_VERSION=8.23.0
ARG LIBCURL_URL="https://curl.se/download/curl-$LIBCURL_VERSION.tar.xz"
ARG LIBCURL_FILE="libcurl.$LIBCURL_VERSION.tar.xz"
ARG LIBCURL_SHA256=8dadd7d2536a314f982ad05a651b713f426bf7d02cc2c76cffb9796f2218e6c5
# ffmpeg's libcurl protocol only speaks http and https
RUN \
  curl -o $LIBCURL_FILE $CURL_OPTS "$LIBCURL_URL" && \
  echo "$LIBCURL_SHA256  $LIBCURL_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBCURL_FILE && cd curl-* && \
  ./configure \
    --disable-shared \
    --enable-static \
    --with-openssl \
    --with-ngtcp2 \
    --with-nghttp3 \
    --with-nghttp2 \
    --with-zlib \
    --with-brotli \
    --with-zstd \
    --with-libidn2 \
    --with-libpsl \
    --disable-dict \
    --disable-file \
    --disable-ftp \
    --disable-gopher \
    --disable-imap \
    --disable-ipfs \
    --disable-ldap \
    --disable-mqtt \
    --disable-pop3 \
    --disable-rtsp \
    --disable-smtp \
    --disable-telnet \
    --disable-tftp \
    --disable-websockets \
    --disable-docs \
    --disable-manual && \
  make -j$(nproc) -C lib install && \
  make -C include install && \
  make install-pkgconfigDATA

# bump: svtav1 /SVTAV1_VERSION=([\d.]+)/ https://gitlab.com/AOMediaCodec/SVT-AV1.git|*
# bump: svtav1 after ./hashupdate Dockerfile SVTAV1 $LATEST
# bump: svtav1 link "Release notes" https://gitlab.com/AOMediaCodec/SVT-AV1/-/releases/v$LATEST
ARG SVTAV1_VERSION=4.3.0
ARG SVTAV1_URL="https://gitlab.com/AOMediaCodec/SVT-AV1/-/archive/v$SVTAV1_VERSION/SVT-AV1-v$SVTAV1_VERSION.tar.bz2"
ARG SVTAV1_FILE="svtav1.$SVTAV1_VERSION.tar.bz2"
ARG SVTAV1_SHA256=9223ce06e6172ad41357ed23b3b00f036e03794b86b0e20ea9ccb3f648b8955d
RUN \
  curl -o $SVTAV1_FILE $CURL_OPTS "$SVTAV1_URL" && \
  echo "$SVTAV1_SHA256  $SVTAV1_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $SVTAV1_FILE && cd SVT-AV1-*/Build && \
  cmake \
    -DBUILD_APPS=OFF \
    -DSVT_AV1_LTO=OFF \
    -DENABLE_AVX512=ON \
    $CMAKE_COMMON_FLAGS \
    .. && \
  make -j$(nproc) install

# has to be before theora
# bump: ogg /OGG_VERSION=([\d.]+)/ https://github.com/xiph/ogg.git|*
# bump: ogg after ./hashupdate Dockerfile OGG $LATEST
# bump: ogg link "CHANGES" https://github.com/xiph/ogg/blob/master/CHANGES
# bump: ogg link "Source diff $CURRENT..$LATEST" https://github.com/xiph/ogg/compare/v$CURRENT..v$LATEST
ARG OGG_VERSION=1.3.6
ARG OGG_URL="https://downloads.xiph.org/releases/ogg/libogg-$OGG_VERSION.tar.xz"
ARG OGG_FILE="ogg.$OGG_VERSION.tar.xz"
ARG OGG_SHA256=5c8253428e181840cd20d41f3ca16557a9cc04bad4a3d04cce84808677fa1061
RUN \
  curl -o $OGG_FILE $CURL_OPTS "$OGG_URL" && \
  echo "$OGG_SHA256  $OGG_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $OGG_FILE && cd libogg-* && \
  ./configure \
    --disable-shared \
    --enable-static && \
  make -j$(nproc) install

# bump: theora /THEORA_VERSION=([\d.]+)/ https://github.com/xiph/theora.git|*
# bump: theora after ./hashupdate Dockerfile THEORA $LATEST
# bump: theora link "Release notes" https://github.com/xiph/theora/releases/tag/v$LATEST
# bump: theora link "Source diff $CURRENT..$LATEST" https://github.com/xiph/theora/compare/v$CURRENT..v$LATEST
ARG THEORA_VERSION=1.2.0
ARG THEORA_URL="https://downloads.xiph.org/releases/theora/libtheora-$THEORA_VERSION.tar.gz"
ARG THEORA_FILE="theora.$THEORA_VERSION.tar.gz"
ARG THEORA_SHA256=279327339903b544c28a92aeada7d0dcfd0397b59c2f368cc698ac56f515906e
RUN \
  curl -o $THEORA_FILE $CURL_OPTS "$THEORA_URL" && \
  echo "$THEORA_SHA256  $THEORA_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $THEORA_FILE && cd libtheora-* && \
  # --build=$(arch)-unknown-linux-gnu helps with guessing the correct build. For some reason,
  # build script can't guess the build type in arm64 (hardware and emulated) environment.
 ./configure \
   --build=$(arch)-unknown-linux-gnu \
   --disable-examples \
   --disable-oggtest \
   --disable-shared \
   --enable-static && \
  make -j$(nproc) install

# bump: twolame /TWOLAME_VERSION=([\d.]+)/ https://github.com/njh/twolame.git|*
# bump: twolame after ./hashupdate Dockerfile TWOLAME $LATEST
# bump: twolame link "Source diff $CURRENT..$LATEST" https://github.com/njh/twolame/compare/v$CURRENT..v$LATEST
ARG TWOLAME_VERSION=0.4.0
ARG TWOLAME_URL="https://github.com/njh/twolame/releases/download/$TWOLAME_VERSION/twolame-$TWOLAME_VERSION.tar.gz"
ARG TWOLAME_FILE="twolame.$TWOLAME_VERSION.tar.gz"
ARG TWOLAME_SHA256=cc35424f6019a88c6f52570b63e1baf50f62963a3eac52a03a800bb070d7c87d
RUN \
  curl -o $TWOLAME_FILE $CURL_OPTS "$TWOLAME_URL" && \
  echo "$TWOLAME_SHA256  $TWOLAME_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $TWOLAME_FILE && cd twolame-* && \
  ./configure \
    --disable-shared \
    --enable-static \
    --disable-sndfile \
    --with-pic && \
  make -j$(nproc) install

# bump: uavs3d /UAVS3D_VERSION=([\d.]+)/ https://github.com/uavs3/uavs3d.git|*
# bump: uavs3d after ./hashupdate Dockerfile UAVS3D $LATEST
# bump: uavs3d link "Source diff $CURRENT..$LATEST" https://github.com/uavs3/uavs3d/compare/$CURRENT..$LATEST
ARG UAVS3D_VERSION=1.2
ARG UAVS3D_URL="https://github.com/uavs3/uavs3d/archive/refs/tags/$UAVS3D_VERSION.tar.gz"
ARG UAVS3D_FILE="uavs3d.$UAVS3D_VERSION.tar.gz"
ARG UAVS3D_SHA256=faa1f1f82badc0603d9944bb5af7b961dd42236e2c3a7aa8fcfc080bbeb5b157
# the 8 bit build rejects 10 bit streams
RUN \
  curl -o $UAVS3D_FILE $CURL_OPTS "$UAVS3D_URL" && \
  echo "$UAVS3D_SHA256  $UAVS3D_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $UAVS3D_FILE && cd uavs3d-* && \
  mkdir build/linux && cd build/linux && \
  cmake3.5 \
    $CMAKE_COMMON_FLAGS \
    -DCOMPILE_10BIT=1 \
    ../.. && \
  make -j$(nproc) install

# bump: vid.stab /VIDSTAB_VERSION=([\d.]+)/ https://github.com/georgmartius/vid.stab.git|*
# bump: vid.stab after ./hashupdate Dockerfile VIDSTAB $LATEST
# bump: vid.stab link "Changelog" https://github.com/georgmartius/vid.stab/blob/master/Changelog
ARG VIDSTAB_VERSION=1.1.2
ARG VIDSTAB_URL="https://github.com/georgmartius/vid.stab/archive/v$VIDSTAB_VERSION.tar.gz"
ARG VIDSTAB_FILE="vidstab.$VIDSTAB_VERSION.tar.gz"
ARG VIDSTAB_SHA256=96db34d48a9e3aa13736a48744b56dfb76731ac9bb5193c716de8534c9fd709d
RUN \
  curl -o $VIDSTAB_FILE $CURL_OPTS "$VIDSTAB_URL" && \
  echo "$VIDSTAB_SHA256  $VIDSTAB_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $VIDSTAB_FILE && cd vid.stab-* && \
  mkdir build && cd build && \
  cmake \
    $CMAKE_COMMON_FLAGS \
    -DUSE_OMP=ON \
    .. && \
  make -j$(nproc) install

# bump: vorbis /VORBIS_VERSION=([\d.]+)/ https://github.com/xiph/vorbis.git|*
# bump: vorbis after ./hashupdate Dockerfile VORBIS $LATEST
# bump: vorbis link "CHANGES" https://github.com/xiph/vorbis/blob/master/CHANGES
# bump: vorbis link "Source diff $CURRENT..$LATEST" https://github.com/xiph/vorbis/compare/v$CURRENT..v$LATEST
ARG VORBIS_VERSION=1.3.7
ARG VORBIS_URL="https://downloads.xiph.org/releases/vorbis/libvorbis-$VORBIS_VERSION.tar.xz"
ARG VORBIS_FILE="vorbis.$VORBIS_VERSION.tar.xz"
ARG VORBIS_SHA256=b33cc4934322bcbf6efcbacf49e3ca01aadbea4114ec9589d1b1e9d20f72954b
RUN \
  curl -o $VORBIS_FILE $CURL_OPTS "$VORBIS_URL" && \
  echo "$VORBIS_SHA256  $VORBIS_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $VORBIS_FILE && cd libvorbis-* && \
  ./configure \
    --disable-shared \
    --enable-static \
    --disable-oggtest && \
  make -j$(nproc) install

# after vorbis; the makefile release bundles minimp3 in place of mpg123, which alpine has no static build of
# bump: libopenmpt /LIBOPENMPT_VERSION=([\d.]+)/ fetch:https://lib.openmpt.org/files/libopenmpt/src/|/libopenmpt-([\d.]+)\+release\.makefile\.tar\.gz/
# bump: libopenmpt after ./hashupdate Dockerfile LIBOPENMPT $LATEST
# bump: libopenmpt link "Changelog" https://lib.openmpt.org/doc/changelog.html
ARG LIBOPENMPT_VERSION=0.8.9
ARG LIBOPENMPT_URL="https://lib.openmpt.org/files/libopenmpt/src/libopenmpt-$LIBOPENMPT_VERSION+release.makefile.tar.gz"
ARG LIBOPENMPT_FILE="libopenmpt.$LIBOPENMPT_VERSION.tar.gz"
ARG LIBOPENMPT_SHA256=9273b88b67973cc69e54d748ab1b749399d6d07695f1c37d0c59f88b4106074f
RUN \
  curl -o $LIBOPENMPT_FILE $CURL_OPTS "$LIBOPENMPT_URL" && \
  echo "$LIBOPENMPT_SHA256  $LIBOPENMPT_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBOPENMPT_FILE && cd libopenmpt-* && \
  make -j$(nproc) \
    PREFIX=/usr/local \
    CXXSTDLIB_PCLIBSPRIVATE=-lstdc++ \
    VERBOSE=2 \
    SHARED_LIB=0 \
    DYNLINK=0 \
    EXAMPLES=0 \
    OPENMPT123=0 \
    TEST=0 \
    NO_MPG123=1 \
    install

# bump: libvpx /VPX_VERSION=([\d.]+)/ https://github.com/webmproject/libvpx.git|*
# bump: libvpx after ./hashupdate Dockerfile VPX $LATEST
# bump: libvpx link "CHANGELOG" https://github.com/webmproject/libvpx/blob/master/CHANGELOG
# bump: libvpx link "Source diff $CURRENT..$LATEST" https://github.com/webmproject/libvpx/compare/v$CURRENT..v$LATEST
ARG VPX_VERSION=1.17.0
ARG VPX_URL="https://github.com/webmproject/libvpx/archive/v$VPX_VERSION.tar.gz"
ARG VPX_FILE="vpx.$VPX_VERSION.tar.gz"
ARG VPX_SHA256=1020f184046187baa2985dbde38e0691f49c44088bca7a1842b0236c6081dc0a
RUN \
  curl -o $VPX_FILE $CURL_OPTS "$VPX_URL" && \
  echo "$VPX_SHA256  $VPX_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $VPX_FILE && cd libvpx-* && \
  ./configure \
    --enable-static \
    --enable-vp9-highbitdepth \
    --disable-shared \
    --disable-unit-tests \
    --disable-tools \
    --disable-examples && \
  make -j$(nproc) install

# bump: libwebp /LIBWEBP_VERSION=([\d.]+)/ https://github.com/webmproject/libwebp.git|^1
# bump: libwebp after ./hashupdate Dockerfile LIBWEBP $LATEST
# bump: libwebp link "Release notes" https://github.com/webmproject/libwebp/releases/tag/v$LATEST
# bump: libwebp link "Source diff $CURRENT..$LATEST" https://github.com/webmproject/libwebp/compare/v$CURRENT..v$LATEST
ARG LIBWEBP_VERSION=1.6.0
ARG LIBWEBP_URL="https://github.com/webmproject/libwebp/archive/v$LIBWEBP_VERSION.tar.gz"
ARG LIBWEBP_FILE="libwebp.$LIBWEBP_VERSION.tar.gz"
ARG LIBWEBP_SHA256=93a852c2b3efafee3723efd4636de855b46f9fe1efddd607e1f42f60fc8f2136
RUN \
  curl -o $LIBWEBP_FILE $CURL_OPTS "$LIBWEBP_URL" && \
  echo "$LIBWEBP_SHA256  $LIBWEBP_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBWEBP_FILE && cd libwebp-* && \
  ./autogen.sh && \
  ./configure \
    --disable-shared \
    --enable-static \
    --with-pic \
    --enable-libwebpmux \
    --disable-libwebpextras \
    --disable-libwebpdemux \
    --disable-sdl \
    --disable-gl \
    --disable-png \
    --disable-jpeg \
    --disable-tiff \
    --disable-gif && \
  make -j$(nproc) install

# x264 only have a stable branch no tags and we checkout commit so no hash is needed
# bump: x264 /X264_COMMIT=([[:xdigit:]]+)/ gitrefs:https://code.videolan.org/videolan/x264.git|re:#^refs/heads/stable$#|@commit
# bump: x264 link "Source diff $CURRENT..$LATEST" https://code.videolan.org/videolan/x264/-/compare/$CURRENT...$LATEST
ARG X264_URL="https://code.videolan.org/videolan/x264.git"
ARG X264_COMMIT=b35605ace3ddf7c1a5d67a2eb553f034aef41d55
RUN \
  git clone "$X264_URL" && cd x264 && \
  git checkout --recurse-submodules $X264_COMMIT && \
  ./configure \
    --enable-pic \
    --enable-static \
    --disable-cli && \
  make -j$(nproc) install

# bump: x265 /X265_VERSION=([\d.]+)/ https://github.com/Multicorewareinc/x265.git|*
# bump: x265 after ./hashupdate Dockerfile X265 $LATEST
# bump: x265 link "Source diff $CURRENT..$LATEST" https://github.com/Multicorewareinc/x265/compare/$CURRENT..$LATEST
ARG X265_VERSION=4.3
ARG X265_URL="https://github.com/Multicorewareinc/x265/releases/download/$X265_VERSION/x265_$X265_VERSION.tar.gz"
ARG X265_FILE="x265.$X265_VERSION.tar.gz"
ARG X265_SHA256=83c53e4c8bbb8f1e33ed59e10a7d621d1d7801ca853910c3eb41f038b8ffb121
# CMAKEFLAGS issue
# https://bitbucket.org/multicoreware/x265_git/issues/620/support-passing-cmake-flags-to-multilibsh
RUN \
  curl -o $X265_FILE $CURL_OPTS "$X265_URL" && \
  echo "$X265_SHA256  $X265_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $X265_FILE && cd x265_*/build/linux && \
  sed -i '/^cmake / s/$/ ${CMAKEFLAGS}/' ./multilib.sh && \
  sed -i '1i #include <cstdint>' ../../source/dynamicHDR10/json11/json11.cpp && \
  MAKEFLAGS="-j$(nproc)" \
  CMAKEFLAGS="-DENABLE_SHARED=OFF -DENABLE_CLI=OFF -DENABLE_ALPHA=ON -DENABLE_HDR10_PLUS=ON $CMAKE_COMMON_FLAGS" \
  ./multilib.sh && \
  make -C 8bit -j$(nproc) install

# bump: xavs2 /XAVS2_VERSION=([\d.]+)/ https://github.com/pkuvcl/xavs2.git|^1
# bump: xavs2 after ./hashupdate Dockerfile XAVS2 $LATEST
# bump: xavs2 link "Release" https://github.com/pkuvcl/xavs2/releases/tag/$LATEST
# bump: xavs2 link "Source diff $CURRENT..$LATEST" https://github.com/pkuvcl/xavs2/compare/v$CURRENT..v$LATEST
ARG XAVS2_VERSION=1.4
ARG XAVS2_URL="https://github.com/pkuvcl/xavs2/archive/refs/tags/$XAVS2_VERSION.tar.gz"
ARG XAVS2_FILE="xavs2.$XAVS2_VERSION.tar.gz"
ARG XAVS2_SHA256=1e6d731cd64cb2a8940a0a3fd24f9c2ac3bb39357d802432a47bc20bad52c6ce
RUN \
  curl -o $XAVS2_FILE $CURL_OPTS "$XAVS2_URL" && \
  echo "$XAVS2_SHA256  $XAVS2_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $XAVS2_FILE && cd xavs2-*/build/linux && \
  # new gcc not happy with some of the code
  CFLAGS="$CFLAGS -Wno-incompatible-pointer-types -Wno-unused-function" \
  # the source has assembler for x86 only
  ./configure \
    $([ "$(arch)" = x86_64 ] || echo --disable-asm) \
    --enable-pic \
    --disable-cli && \
  make -j$(nproc) install

# http://websvn.xvid.org/cvs/viewvc.cgi/trunk/xvidcore/build/generic/configure.in?revision=2146&view=markup
# bump: xvid /XVID_VERSION=([\d.]+)/ svn:https://anonymous:@svn.xvid.org|/^release-(.*)$/|/_/./|^1
# bump: xvid after ./hashupdate Dockerfile XVID $LATEST
# add extra CFLAGS that are not enabled by -O3
ARG XVID_VERSION=1.3.7
ARG XVID_URL="https://downloads.xvid.com/downloads/xvidcore-$XVID_VERSION.tar.bz2"
ARG XVID_FILE="xvid.$XVID_VERSION.tar.bz2"
ARG XVID_SHA256=aeeaae952d4db395249839a3bd03841d6844843f5a4f84c271ff88f7aa1acff7
RUN \
  curl -o $XVID_FILE $CURL_OPTS "$XVID_URL" && \
  echo "$XVID_SHA256  $XVID_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $XVID_FILE && cd xvidcore/build/generic && \
  # gnu18 to fix issue type own bool typedef
  CFLAGS="$CFLAGS -std=gnu18 -fstrength-reduce -ffast-math" ./configure && \
  make -j$(nproc) && make install

# bump: xeve /XEVE_VERSION=([\d.]+)/ https://github.com/mpeg5/xeve.git|*
# bump: xeve after ./hashupdate Dockerfile XEVE $LATEST
# bump: xeve link "CHANGELOG" https://github.com/mpeg5/xeve/releases/tag/v$LATEST
# TODO: better -DARM? possible to build on non arm and intel?
ARG XEVE_VERSION=0.7.1
ARG XEVE_URL="https://github.com/mpeg5/xeve/archive/refs/tags/v$XEVE_VERSION.tar.gz"
ARG XEVE_FILE="xeve.$XEVE_VERSION.tar.gz"
ARG XEVE_SHA256=5d1249212f431816b4723937c9ec8491b45ee1bb75c0f46692deaf7f59fbf19c
RUN \
  curl -o $XEVE_FILE $CURL_OPTS "$XEVE_URL" && \
  echo "$XEVE_SHA256  $XEVE_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $XEVE_FILE && cd xeve-* && \
  echo v$XEVE_VERSION > version.txt && \
  mkdir build && cd build && \
  cmake \
    -DARM="$(if [ $(uname -m) == aarch64 ]; then echo TRUE; else echo FALSE; fi)" \
    $CMAKE_COMMON_FLAGS \
    .. && \
  make -j$(nproc) install

# bump: xevd /XEVD_VERSION=([\d.]+)/ https://github.com/mpeg5/xevd.git|*
# bump: xevd after ./hashupdate Dockerfile XEVD $LATEST
# bump: xevd link "CHANGELOG" https://github.com/mpeg5/xevd/releases/tag/v$LATEST
# TODO: better -DARM? possible to build on non arm and intel?
ARG XEVD_VERSION=0.8.0
ARG XEVD_URL="https://github.com/mpeg5/xevd/archive/refs/tags/v$XEVD_VERSION.tar.gz"
ARG XEVD_FILE="xevd.$XEVD_VERSION.tar.gz"
ARG XEVD_SHA256=258d626fbb6c7ea1677b4fb0ffed3eaca2ec312810d6a76f67359fdc16068472
RUN \
  curl -o $XEVD_FILE $CURL_OPTS "$XEVD_URL" && \
  echo "$XEVD_SHA256  $XEVD_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $XEVD_FILE && cd xevd-* && \
  echo v$XEVD_VERSION > version.txt && \
  mkdir build && cd build && \
  cmake \
    -DARM="$(if [ $(uname -m) == aarch64 ]; then echo TRUE; else echo FALSE; fi)" \
    $CMAKE_COMMON_FLAGS \
    .. && \
  make -j$(nproc) install

# bump: zimg /ZIMG_VERSION=([\d.]+)/ https://github.com/sekrit-twc/zimg.git|*
# bump: zimg after ./hashupdate Dockerfile ZIMG $LATEST
# bump: zimg link "ChangeLog" https://github.com/sekrit-twc/zimg/blob/master/ChangeLog
ARG ZIMG_VERSION=3.0.6
ARG ZIMG_URL="https://github.com/sekrit-twc/zimg/archive/release-$ZIMG_VERSION.tar.gz"
ARG ZIMG_FILE="zimg.$ZIMG_VERSION.tar.gz"
ARG ZIMG_SHA256=be89390f13a5c9b2388ce0f44a5e89364a20c1c57ce46d382b1fcc3967057577
RUN \
  curl -o $ZIMG_FILE $CURL_OPTS "$ZIMG_URL" && \
  echo "$ZIMG_SHA256  $ZIMG_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $ZIMG_FILE && cd zimg-* && \
  ./autogen.sh && \
  ./configure \
    --disable-shared \
    --enable-static && \
  make -j$(nproc) install

# bump: libjxl /LIBJXL_VERSION=([\d.]+)/ https://github.com/libjxl/libjxl.git|^0
# bump: libjxl after ./hashupdate Dockerfile LIBJXL $LATEST
# bump: libjxl after HWY=$(curl -sL https://raw.githubusercontent.com/libjxl/libjxl/v$LATEST/deps.sh | sed -n 's/^THIRD_PARTY_HIGHWAY="\([0-9a-f]*\)".*/\1/p') && V=$(git ls-remote --tags https://github.com/google/highway | awk -v c=$HWY '$1==c {sub("refs/tags/","",$2); sub("\\^\\{\\}","",$2); print $2}') && sed -i -E "s/^ARG HIGHWAY_VERSION=.*/ARG HIGHWAY_VERSION=$V/" Dockerfile && ./hashupdate Dockerfile HIGHWAY $V
# bump: libjxl link "Changelog" https://github.com/libjxl/libjxl/blob/main/CHANGELOG.md
# highway is the only third_party source of libjxl this build uses, pinned by libjxl deps.sh and bumped with libjxl
# highway is built here as its static build is not available in alpine
ARG HIGHWAY_VERSION=1.2.0
ARG HIGHWAY_URL="https://github.com/google/highway/releases/download/$HIGHWAY_VERSION/highway-$HIGHWAY_VERSION.tar.gz"
ARG HIGHWAY_FILE="highway.$HIGHWAY_VERSION.tar.gz"
ARG HIGHWAY_SHA256=58e9d5d41d6573ad15245ad76aec53a69499ca7480c092d899c4424812ed906f
RUN \
  curl -o $HIGHWAY_FILE $CURL_OPTS "$HIGHWAY_URL" && \
  echo "$HIGHWAY_SHA256  $HIGHWAY_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $HIGHWAY_FILE && cd highway-* && \
  cmake -B build \
    $CMAKE_COMMON_FLAGS \
    -DHWY_ENABLE_CONTRIB=OFF \
    -DHWY_ENABLE_EXAMPLES=OFF \
    -DHWY_ENABLE_TESTS=OFF && \
  cmake --build build -j$(nproc) && \
  cmake --install build

ARG LIBJXL_VERSION=0.13.0
ARG LIBJXL_URL="https://github.com/libjxl/libjxl/archive/refs/tags/v${LIBJXL_VERSION}.tar.gz"
ARG LIBJXL_FILE="libjxl.$LIBJXL_VERSION.tar.gz"
ARG LIBJXL_SHA256=24d18c9af2d1f5a17730b3f8d3f70a5c16e5ac303f5d9d5fe9dc00cf7ca82af2
RUN \
  curl -o $LIBJXL_FILE $CURL_OPTS "$LIBJXL_URL" && \
  echo "$LIBJXL_SHA256  $LIBJXL_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBJXL_FILE && cd libjxl-* && \
  cmake -B build \
    $CMAKE_COMMON_FLAGS \
    -DCMAKE_INSTALL_PREFIX=/usr/local \
    -DBUILD_TESTING=OFF \
    -DJPEGXL_ENABLE_PLUGINS=OFF \
    -DJPEGXL_ENABLE_BENCHMARK=OFF \
    -DJPEGXL_ENABLE_COVERAGE=OFF \
    -DJPEGXL_ENABLE_EXAMPLES=OFF \
    -DJPEGXL_ENABLE_FUZZERS=OFF \
    -DJPEGXL_ENABLE_SJPEG=OFF \
    -DJPEGXL_ENABLE_SKCMS=OFF \
    -DJPEGXL_ENABLE_VIEWERS=OFF \
    -DJPEGXL_ENABLE_TOOLS=OFF \
    -DJPEGXL_ENABLE_TRANSCODE_JPEG=OFF \
    -DJPEGXL_FORCE_SYSTEM_GTEST=ON \
    -DJPEGXL_FORCE_SYSTEM_BROTLI=ON \
    -DJPEGXL_FORCE_SYSTEM_HWY=ON && \
  cmake --build build -j$(nproc) && \
  cmake --install build && \
  # libjxl.pc and libjxl_cms.pc carry -lstdc++ already, libjxl_threads.pc does not
  sed -i 's/-ljxl_threads/-ljxl_threads -lstdc++ /' /usr/local/lib/pkgconfig/libjxl_threads.pc

# bump: libzmq /LIBZMQ_VERSION=([\d.]+)/ https://github.com/zeromq/libzmq.git|*
# bump: libzmq after ./hashupdate Dockerfile LIBZMQ $LATEST
# bump: libzmq link "NEWS" https://github.com/zeromq/libzmq/blob/master/NEWS
ARG LIBZMQ_VERSION=4.3.5
ARG LIBZMQ_URL="https://github.com/zeromq/libzmq/releases/download/v${LIBZMQ_VERSION}/zeromq-${LIBZMQ_VERSION}.tar.gz"
ARG LIBZMQ_FILE="libzmq.$LIBZMQ_VERSION.tar.gz"
ARG LIBZMQ_SHA256=6653ef5910f17954861fe72332e68b03ca6e4d9c7160eb3a8de5a5a913bfab43
RUN \
  curl -o $LIBZMQ_FILE $CURL_OPTS "$LIBZMQ_URL" && \
  echo "$LIBZMQ_SHA256  $LIBZMQ_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $LIBZMQ_FILE && cd zeromq-* && \
  # fix sha1_init symbol collision with libssh
  grep -r -l sha1_init external/sha1* | xargs sed -i 's/sha1_init/zeromq_sha1_init/g' && \
  ./configure \
    --disable-shared \
    --disable-perf \
    --disable-curve-keygen \
    --without-docs \
    --enable-static && \
  make -j$(nproc) install

# ffmpeg only decodes, so no capture interfaces and no png page export
COPY --link --from=zvbi /zvbi/ /zvbi/
RUN \
  cd zvbi && \
  ac_cv_lib_png_png_destroy_write_struct=no \
  ./configure \
    --disable-dependency-tracking \
    --disable-shared \
    --enable-static \
    --with-pic \
    --disable-v4l \
    --disable-dvb \
    --disable-proxy \
    --disable-nls && \
  make -j$(nproc) -C src install && \
  make install-pkgconfigDATA

# bump: vvenc /VVENC_VERSION=([\d.]+)/ https://github.com/fraunhoferhhi/vvenc.git|*
# bump: vvenc after ./hashupdate Dockerfile VVENC $LATEST
# bump: vvenc link "CHANGELOG" https://github.com/fraunhoferhhi/vvenc/releases/tag/v$LATEST
ARG VVENC_VERSION=1.14.0
ARG VVENC_URL="https://github.com/fraunhoferhhi/vvenc/archive/refs/tags/v$VVENC_VERSION.tar.gz"
ARG VVENC_FILE="vvenc.$VVENC_VERSION.tar.gz"
ARG VVENC_SHA256=dd43d061d59dbc0d9b9ae5b99cb40672877dd811646228938f065798939ee174
RUN \
  curl -o $VVENC_FILE $CURL_OPTS "$VVENC_URL" && \
  echo "$VVENC_SHA256  $VVENC_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $VVENC_FILE && cd vvenc-* && \
  cmake \
    -S . \
    -B build/release-static \
    -DVVENC_ENABLE_WERROR=OFF \
    -DVVENC_LIBRARY_ONLY=ON \
    -DVVENC_ENABLE_LINK_TIME_OPT=OFF \
    $CMAKE_COMMON_FLAGS \
    -DCMAKE_INSTALL_PREFIX=/usr/local && \
  cmake --build build/release-static -j$(nproc) && \
  cmake --build build/release-static --target install

# bump: whispercpp /WHISPERCPP_VERSION=([\d.]+)/ https://github.com/ggml-org/whisper.cpp.git|^1
# bump: whispercpp after ./hashupdate Dockerfile WHISPERCPP $LATEST
# bump: whispercpp link "Release notes" https://github.com/ggml-org/whisper.cpp/releases/tag/v$LATEST
ARG WHISPERCPP_VERSION=1.9.6
ARG WHISPERCPP_URL="https://github.com/ggml-org/whisper.cpp/archive/refs/tags/v$WHISPERCPP_VERSION.tar.gz"
ARG WHISPERCPP_FILE="whispercpp.$WHISPERCPP_VERSION.tar.gz"
ARG WHISPERCPP_SHA256=7ab15dc88022d2425ad94dcffd8abbf1b6d7018089b4e48d6b40780738e0b445
RUN \
  curl -o $WHISPERCPP_FILE $CURL_OPTS "$WHISPERCPP_URL" && \
  echo "$WHISPERCPP_SHA256  $WHISPERCPP_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $WHISPERCPP_FILE && cd whisper.cpp-* && \
  cmake -B build -G Ninja \
    $CMAKE_COMMON_FLAGS \
    -DGGML_NATIVE=OFF \
    -DWHISPER_BUILD_TESTS=OFF \
    -DWHISPER_BUILD_EXAMPLES=OFF && \
  cmake --build build -j$(nproc) && \
  cmake --build build --target install && \
  # whisper.pc has the static libraries in the wrong order, misses ggml-cpu and the C++/OpenMP runtimes
  sed -i 's/^Libs:.*/Libs: -L${libdir} -lwhisper -lggml -lggml-cpu -lggml-base -lstdc++ -lm -fopenmp/' /usr/local/lib/pkgconfig/whisper.pc

# bump: ffmpeg /FFMPEG_VERSION=([\d.]+)/ https://github.com/FFmpeg/FFmpeg.git|*
# bump: ffmpeg after ./hashupdate Dockerfile FFMPEG $LATEST
# bump: ffmpeg link "Changelog" https://github.com/FFmpeg/FFmpeg/blob/n$LATEST/Changelog
# bump: ffmpeg link "Source diff $CURRENT..$LATEST" https://github.com/FFmpeg/FFmpeg/compare/n$CURRENT..n$LATEST
ARG FFMPEG_VERSION=9.1
ARG FFMPEG_URL="https://ffmpeg.org/releases/ffmpeg-$FFMPEG_VERSION.tar.xz"
ARG FFMPEG_FILE="ffmpeg.$FFMPEG_VERSION.tar.xz"
ARG FFMPEG_SHA256=1a4d394ae63d190a526cd052eb4415c156b5c5e2df37efab41a7de0b8fde2433
# sed changes --toolchain=hardened -pie to -static-pie
#
# ldflags stack-size=2097152 is to increase default stack size from 128KB (musl default) to something
# more similar to glibc (2MB). This fixing segfault with libaom-av1 and libsvtav1 as they seems to pass
# large things on the stack.
RUN \
  curl -o $FFMPEG_FILE $CURL_OPTS "$FFMPEG_URL" && \
  echo "$FFMPEG_SHA256  $FFMPEG_FILE" | sha256sum -c - && \
  tar $TAR_OPTS $FFMPEG_FILE && cd ffmpeg-* && \
  FDKAAC_FLAGS=$(if [[ -n "$ENABLE_FDKAAC" ]] ;then echo " --enable-libfdk-aac --enable-libfdk-xhe-aac --enable-nonfree " ;else echo ""; fi) && \
  sed -i 's/add_ldexeflags -fPIE -pie/add_ldexeflags -fPIE -static-pie/' configure && \
  ./configure \
  --pkg-config-flags="--static" \
  --extra-cflags="-fopenmp" \
  --extra-ldflags="-fopenmp -Wl,-z,stack-size=2097152" \
  --toolchain=hardened \
  --disable-debug \
  --disable-shared \
  --disable-ffplay \
  --enable-static \
  --enable-gpl \
  --enable-version3 \
  $FDKAAC_FLAGS \
  --enable-cairo \
  --enable-chromaprint \
  --enable-fontconfig \
  --enable-gray \
  --enable-iconv \
  --enable-lcms2 \
  --enable-libaom \
  --enable-libaribb24 \
  --enable-libass \
  --enable-libbluray \
  --enable-libcurl \
  --enable-libdav1d \
  --enable-libdavs2 \
  --enable-libdvdnav \
  --enable-libdvdread \
  --enable-libfreetype \
  --enable-libfribidi \
  --enable-libgme \
  --enable-libgsm \
  --enable-libharfbuzz \
  --enable-libjxl \
  --enable-libkvazaar \
  --enable-libmodplug \
  --enable-libmp3lame \
  --enable-libmysofa \
  --enable-liboapv \
  --enable-libopencore-amrnb \
  --enable-libopencore-amrwb \
  --enable-libopenjpeg \
  --enable-libopenmpt \
  --enable-libopus \
  --enable-librabbitmq \
  --enable-librav1e \
  --enable-librsvg \
  --enable-librtmp \
  --enable-librubberband \
  --enable-libshine \
  --enable-libsnappy \
  --enable-libsoxr \
  --enable-libspeex \
  --enable-libsrt \
  --enable-libssh \
  --enable-libsvtav1 \
  --enable-libtheora \
  --enable-libtwolame \
  --enable-libuavs3d \
  --enable-libvidstab \
  --enable-libvmaf \
  --enable-libvo-amrwbenc \
  --enable-libvorbis \
  --enable-libvpx \
  --enable-libvvenc \
  --enable-libwebp \
  --enable-libx264 \
  --enable-libx265 \
  --enable-libxavs2 \
  --enable-libxevd \
  --enable-libxeve \
  --enable-libxml2 \
  --enable-libxvid \
  --enable-libzimg \
  --enable-libzmq \
  --enable-libzvbi \
  --enable-openssl \
  --enable-whisper \
  || (cat ffbuild/config.log ; false) && \
  make -j$(nproc) install

RUN \
  EXPAT_VERSION=$(pkg-config --modversion expat) \
  FFTW_VERSION=$(pkg-config --modversion fftw3) \
  FONTCONFIG_VERSION=$(pkg-config --modversion fontconfig) \
  FREETYPE_VERSION=$(pkg-config --modversion freetype2) \
  FRIBIDI_VERSION=$(pkg-config --modversion fribidi) \
  LIBFFI_VERSION=$(pkg-config --modversion libffi) \
  LIBSAMPLERATE_VERSION=$(pkg-config --modversion samplerate) \
  LIBVO_AMRWBENC_VERSION=$(pkg-config --modversion vo-amrwbenc) \
  LIBXML2_VERSION=$(pkg-config --modversion libxml-2.0) \
  NGHTTP2_VERSION=$(pkg-config --modversion libnghttp2) \
  NGHTTP3_VERSION=$(pkg-config --modversion libnghttp3) \
  OPENSSL_VERSION=$(pkg-config --modversion openssl) \
  PCRE2_VERSION=$(pkg-config --modversion libpcre2-8) \
  PIXMAN_VERSION=$(pkg-config --modversion pixman-1) \
  SNAPPY_VERSION=$(apk info -a snappy $APK_OPTS | head -n1 | awk '{print $1}' | sed -e 's/snappy-//') \
  SOXR_VERSION=$(pkg-config --modversion soxr) \
  ZVBI_VERSION=$(pkg-config --modversion zvbi-0.2) \
  jq -n \
  '{ \
  chromaprint: env.CHROMAPRINT_VERSION, \
  expat: env.EXPAT_VERSION, \
  "libfdk-aac": env.FDK_AAC_VERSION, \
  ffmpeg: env.FFMPEG_VERSION, \
  fftw: env.FFTW_VERSION, \
  fontconfig: env.FONTCONFIG_VERSION, \
  lcms2: env.LCMS2_VERSION, \
  libaom: env.AOM_VERSION, \
  libaribb24: env.LIBARIBB24_VERSION, \
  libass: env.LIBASS_VERSION, \
  libbluray: env.LIBBLURAY_VERSION, \
  libcurl: env.LIBCURL_VERSION, \
  libdav1d: env.DAV1D_VERSION, \
  libdavs2: env.DAVS2_VERSION, \
  libdvdcss: env.LIBDVDCSS_VERSION, \
  libdvdnav: env.LIBDVDNAV_VERSION, \
  libdvdread: env.LIBDVDREAD_VERSION, \
  libffi: env.LIBFFI_VERSION, \
  libfreetype: env.FREETYPE_VERSION, \
  libfribidi: env.FRIBIDI_VERSION, \
  libgme: env.LIBGME_VERSION, \
  libgsm: env.LIBGSM_VERSION, \
  libharfbuzz: env.LIBHARFBUZZ_VERSION, \
  libjxl: env.LIBJXL_VERSION, \
  libkvazaar: env.KVAZAAR_VERSION, \
  libmodplug: env.LIBMODPLUG_VERSION, \
  libmp3lame: env.MP3LAME_VERSION, \
  libmysofa: env.LIBMYSOFA_VERSION, \
  liboapv: env.OPENAPV_VERSION, \
  libogg: env.OGG_VERSION, \
  libopencoreamr: env.OPENCOREAMR_VERSION, \
  libopenjpeg: env.OPENJPEG_VERSION, \
  libopenmpt: env.LIBOPENMPT_VERSION, \
  libopus: env.OPUS_VERSION, \
  librabbitmq: env.LIBRABBITMQ_VERSION, \
  librav1e: env.RAV1E_VERSION, \
  librsvg: env.LIBRSVG_VERSION, \
  librtmp: env.LIBRTMP_COMMIT, \
  librubberband: env.RUBBERBAND_VERSION, \
  libsamplerate: env.LIBSAMPLERATE_VERSION, \
  libshine: env.LIBSHINE_VERSION, \
  libsnappy: env.SNAPPY_VERSION, \
  libsoxr: env.SOXR_VERSION, \
  libspeex: env.SPEEX_VERSION, \
  libsrt: env.SRT_VERSION, \
  libssh: env.LIBSSH_VERSION, \
  libsvtav1: env.SVTAV1_VERSION, \
  libtheora: env.THEORA_VERSION, \
  libtwolame: env.TWOLAME_VERSION, \
  libunibreak: env.LIBUNIBREAK_VERSION, \
  libuavs3d: env.UAVS3D_VERSION, \
  libvidstab: env.VIDSTAB_VERSION, \
  libvmaf: env.VMAF_VERSION, \
  libvo_amrwbenc: env.LIBVO_AMRWBENC_VERSION, \
  libvorbis: env.VORBIS_VERSION, \
  libvpx: env.VPX_VERSION, \
  libvvenc: env.VVENC_VERSION, \
  libwebp: env.LIBWEBP_VERSION, \
  libx264: env.X264_COMMIT, \
  libx265: env.X265_VERSION, \
  libxavs2: env.XAVS2_VERSION, \
  libxevd: env.XEVD_VERSION, \
  libxeve: env.XEVE_VERSION, \
  libxml2: env.LIBXML2_VERSION, \
  libxvid: env.XVID_VERSION, \
  libzimg: env.ZIMG_VERSION, \
  libzmq: env.LIBZMQ_VERSION, \
  libzvbi: env.ZVBI_VERSION, \
  nghttp2: env.NGHTTP2_VERSION, \
  nghttp3: env.NGHTTP3_VERSION, \
  ngtcp2: env.NGTCP2_VERSION, \
  openssl: env.OPENSSL_VERSION, \
  pcre2: env.PCRE2_VERSION, \
  pixman: env.PIXMAN_VERSION, \
  whispercpp: env.WHISPERCPP_VERSION, \
  } \
  | if env.ENABLE_FDKAAC == "" then del(."libfdk-aac") end \
  | if env.ENABLE_LIBDVDCSS == "" then del(.libdvdcss) end' > /versions.json

# make sure binaries has no dependencies, is relro, pie and stack nx
RUN \
  for f in /usr/local/bin/ffmpeg /usr/local/bin/ffprobe; do \
    NOEXTLIBS=$(test "$(ldd "$f" | wc -l)" -eq 1 && echo yes || echo no) && \
    RELRO=$(readelf -l "$f" | grep -q GNU_RELRO && echo yes || echo no) && \
    BIND_NOW=$(readelf -d "$f" | grep -q BIND_NOW && echo yes || echo no) && \
    PIE=$(readelf -h "$f" | grep -q DYN && echo yes || echo no) && \
    STACKNX=$(readelf -W -l "$f" | grep GNU_STACK | grep -q -v RWE && echo yes || echo no) && \
    file "$f" && \
    echo "No external libs: $NOEXTLIBS" && \
    echo "Relocate read-only: $RELRO" && \
    echo "Resolve at startup: $BIND_NOW" && \
    echo "Position independent code: $PIE" && \
    echo "Stack non-executable: $STACKNX" && \
    [ "$NOEXTLIBS" = "yes" ] && \
    [ "$RELRO" = "yes" ] && \
    [ "$BIND_NOW" = "yes" ] && \
    [ "$PIE" = "yes" ] && \
    [ "$STACKNX" = "yes" ] || exit 1; \
  done

# some basic fonts that don't take up much space
RUN apk add $APK_OPTS font-terminus font-inconsolata font-dejavu font-awesome

FROM scratch AS final1
COPY --link --from=builder /usr/local/bin/ffmpeg /
COPY --link --from=builder /usr/local/bin/ffprobe /
COPY --link --from=builder /versions.json /
COPY --link --from=builder /usr/local/share/doc/ffmpeg/* /doc/
COPY --link --from=builder /etc/ssl/cert.pem /etc/ssl/cert.pem
COPY --link --from=builder /etc/fonts/ /etc/fonts/
COPY --link --from=builder /usr/share/fonts/ /usr/share/fonts/
COPY --link --from=builder /usr/share/consolefonts/ /usr/share/consolefonts/
COPY --link --from=builder /var/cache/fontconfig/ /var/cache/fontconfig/

# sanity tests
RUN ["/ffmpeg", "-version"]
RUN ["/ffprobe", "-version"]
RUN ["/ffmpeg", "-hide_banner", "-buildconf"]
RUN ["/ffmpeg", "-hide_banner", "-h", "filter=whisper"]
# stack size
RUN ["/ffmpeg", "-f", "lavfi", "-i", "testsrc", "-c:v", "libsvtav1", "-t", "100ms", "-f", "null", "-"]
# dns
RUN ["/ffprobe", "-i", "https://github.com/favicon.ico"]
# tls/https certs and check that -tls_verify 1 is default in 9.0
RUN ["/ffprobe", "-ca_file", "/etc/ssl/cert.pem", "-i", "https://github.com/favicon.ico"]
# svg
RUN ["/ffprobe", "-i", "https://github.githubassets.com/favicons/favicon.svg"]
# vvenc
RUN ["/ffmpeg", "-f", "lavfi", "-i", "testsrc", "-c:v", "libvvenc", "-t", "100ms", "-f", "null", "-"]
# x265 regression
RUN ["/ffmpeg", "-f", "lavfi", "-i", "testsrc", "-c:v", "libx265", "-t", "100ms", "-f", "null", "-"]

# clamp all files into one layer
FROM scratch AS final2
COPY --link --from=final1 / /

FROM final2
LABEL maintainer="Mattias Wadman mattias.wadman@gmail.com"
ENTRYPOINT ["/ffmpeg"]
