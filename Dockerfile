FROM hepdock/root:6.34.02-ubuntu24.04 AS mg5

LABEL org.opencontainers.image.source="https://github.com/tueda/hep-env"
LABEL org.opencontainers.image.description="Container image for high-energy physics tools"
LABEL org.opencontainers.image.licenses="MIT"

SHELL ["/bin/bash", "-o", "pipefail", "-c"]
WORKDIR /opt
ENV LANG=C.UTF-8

# Building LHAPDF6 requires: cython3
# Python 3.12 f2py for MG5 reweighting/MadSpin on-shell mode requires: meson
# Building Pythia8 requires: rsync
# Building Delphes (from MadAnalysis5) requires: tcl
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    cython3=3.0.* \
    ghostscript=10.02.* \
    gnuplot-nox=6.0.* \
    libboost-all-dev=1.83.* \
    meson=1.3.* \
    pigz=2.* \
    python3-lxml=5.2.* \
    python3-matplotlib=3.6.* \
    python3-pip=24.* \
    python3-requests=2.31.* \
    python3-scipy=1.11.* \
    python3-semantic-version=2.10.* \
    rsync=3.2.* \
    tcl=8.6.* \
    texlive-latex-base=2023.* \
    texlive-latex-recommended=2023.* \
    vim=2:9.1.* \
    && rm -rf /var/lib/apt/lists/*

# MadAnalysis5 dependencies.
RUN wget -nv https://raw.githubusercontent.com/MadAnalysis/madanalysis5/refs/heads/main/requirements.txt \
    && python3 -m pip install --no-cache-dir --break-system-packages -r requirements.txt \
    && rm -f requirements.txt

# Install useful Python packages for physics analysis.
RUN python3 -m pip install --no-cache-dir --break-system-packages \
    uproot==5.7.* \
    vector==1.8.*

ARG MG5_URL=https://launchpad.net/mg5amcnlo/3.0/3.8.x/+download/MG5_aMC_v3.8.1.tar.gz
ARG MG5_SHA256=281b9055af99f45217dc99378c520215f3129e65a9ab2fde6636e274aa6cd692

ARG MG5_DIR=/opt/MG5_aMC
ARG HEPTOOLS_DIR=$MG5_DIR/HEPTools
ARG MA5_DIR=$HEPTOOLS_DIR/madanalysis5/madanalysis5
ARG DATA_DIR=/data

ENV MG5_NO_REFRESH_HEPTOOLS_INSTALLERS=1
ENV MA5_NO_AUTOREBUILD=1

RUN mkdir $DATA_DIR

# Install MadGraph5_aMC@NLO.
# We exclude macOS metadata files.
RUN --mount=type=bind,source=scripts/apply-patches.sh,target=/tmp/apply-patches.sh,readonly \
    --mount=type=bind,source=patches/mg5amcnlo/allow-skipping-heptools-installers-refresh,target=/tmp/patches1,readonly \
    wget -nv -O mg5.tar.gz "$MG5_URL" \
    && echo "$MG5_SHA256  mg5.tar.gz" | sha256sum -c - \
    && tar \
    --exclude='._*' \
    --exclude='*/._*' \
    --exclude='.DS_Store' \
    --exclude='*/.DS_Store' \
    --exclude='__MACOSX' \
    --exclude='__MACOSX/*' \
    --exclude='*/__MACOSX' \
    --exclude='*/__MACOSX/*' \
    -xzf mg5.tar.gz \
    && rm -f mg5.tar.gz \
    && mv MG5_* MG5_aMC \
    && /tmp/apply-patches.sh /tmp/patches1 $MG5_DIR \
    && mv $MG5_DIR/models $DATA_DIR \
    && ln -s $DATA_DIR/models $MG5_DIR/models

# Disable automatic updates.
RUN echo "n" | $MG5_DIR/bin/mg5_aMC \
    && echo "set auto_update 0" | $MG5_DIR/bin/mg5_aMC \
    && grep -q "^auto_update = 0 #" $MG5_DIR/input/mg5_configuration.txt

# Enable automatic Python2 -> Python3 model conversion.
RUN echo "set auto_convert_model T" | $MG5_DIR/bin/mg5_aMC \
    && grep -q "^auto_convert_model = True" $MG5_DIR/input/mg5_configuration.txt

# Enable pigz.
RUN echo "set use_pigz True" | $MG5_DIR/bin/mg5_aMC \
    && grep -q "^use_pigz = True #" $MG5_DIR/input/mg5_configuration.txt

# Set the HEPTools installation directory using the absolute path.
# Note that https://github.com/mg5amcnlo/mg5amcnlo/commit/130e38c sets
# the default value to './HEPTools'.
RUN echo "heptools_install_dir = $HEPTOOLS_DIR" >>"$MG5_DIR/input/mg5_configuration.txt"

# Install the CUDACPP SIMD/GPU output plugin.
# This first HEPTools installation also downloads HEPToolsInstallers.
# Note that with heptools_install_dir set, MG5 uses XDG_CONFIG_HOME when
# saving most installed-tool paths. Currently, MG5 does not use it for CUDACPP
# or MadAnalysis5, but future versions may.
RUN --mount=type=bind,source=scripts/apply-patches.sh,target=/tmp/apply-patches.sh,readonly \
    --mount=type=bind,source=patches/HEPToolsInstallers/install-emela-boost-path,target=/tmp/patches1,readonly \
    --mount=type=bind,source=patches/HEPToolsInstallers/update-hepmc-config-guess,target=/tmp/patches2,readonly \
    echo "install cudacpp" | XDG_CONFIG_HOME="$MG5_DIR/input" $MG5_DIR/bin/mg5_aMC \
    && test -s $MG5_DIR/PLUGIN/CUDACPP_OUTPUT/VERSION.txt \
    && /tmp/apply-patches.sh /tmp/patches1 $HEPTOOLS_DIR/HEPToolsInstallers \
    && /tmp/apply-patches.sh /tmp/patches2 $HEPTOOLS_DIR/HEPToolsInstallers

# Install LHAPDF6.
RUN --mount=type=bind,source=scripts/apply-patches.sh,target=/tmp/apply-patches.sh,readonly \
    --mount=type=bind,source=patches/lhapdf/migrate-to-requiring-py3,target=/tmp/patches1,readonly \
    echo "install lhapdf6" | XDG_CONFIG_HOME="$MG5_DIR/input" MAKEFLAGS="-j$(nproc)" $MG5_DIR/bin/mg5_aMC \
    && grep -q "^lhapdf_py3 = $HEPTOOLS_DIR/lhapdf6_py3/bin/lhapdf-config #" $MG5_DIR/input/mg5_configuration.txt \
    && /tmp/apply-patches.sh /tmp/patches1 $HEPTOOLS_DIR/lhapdf6_py3 \
    && mv $HEPTOOLS_DIR/lhapdf6_py3/share/LHAPDF $DATA_DIR \
    && ln -s $DATA_DIR/LHAPDF $HEPTOOLS_DIR/lhapdf6_py3/share/LHAPDF

# Install eMELA.
RUN echo "install eMELA" | XDG_CONFIG_HOME="$MG5_DIR/input" MAKEFLAGS="-j$(nproc)" $MG5_DIR/bin/mg5_aMC \
    && grep -q "^eMELA = $HEPTOOLS_DIR/bin/eMELA-config #" $MG5_DIR/input/mg5_configuration.txt

# Install HepMC2.
RUN echo "install hepmc" | XDG_CONFIG_HOME="$MG5_DIR/input" MAKEFLAGS="-j$(nproc)" $MG5_DIR/bin/mg5_aMC \
    && grep -q "^hepmc_path = $HEPTOOLS_DIR/hepmc #" $MG5_DIR/input/mg5_configuration.txt

# Install Pythia8.
RUN echo "install pythia8" | XDG_CONFIG_HOME="$MG5_DIR/input" MAKEFLAGS="-j$(nproc)" $MG5_DIR/bin/mg5_aMC \
    && grep -q "^pythia8_path = $HEPTOOLS_DIR/pythia8 #" $MG5_DIR/input/mg5_configuration.txt \
    && grep -q "^mg5amc_py8_interface_path = $HEPTOOLS_DIR/MG5aMC_PY8_interface #" $MG5_DIR/input/mg5_configuration.txt

# Install MadAnalysis5. This step also installs FastJet.
RUN --mount=type=bind,source=scripts/apply-patches.sh,target=/tmp/apply-patches.sh,readonly \
    --mount=type=bind,source=patches/madanalysis5/log-open-failure,target=/tmp/patches1,readonly \
    --mount=type=bind,source=patches/madanalysis5/read-only-environment-support,target=/tmp/patches2,readonly \
    --mount=type=bind,source=scripts/fix-ma5-version.py,target=/tmp/fix-ma5-version.py,readonly \
    echo "install MadAnalysis5" | XDG_CONFIG_HOME="$MG5_DIR/input" $MG5_DIR/bin/mg5_aMC \
    && grep -q "^madanalysis5_path = $MA5_DIR #" $MG5_DIR/input/mg5_configuration.txt \
    && test -s $MA5_DIR/tools/fastjet/bin/fastjet-config \
    && /tmp/apply-patches.sh /tmp/patches1 $MA5_DIR \
    && /tmp/apply-patches.sh /tmp/patches2 $MA5_DIR \
    && /tmp/fix-ma5-version.py $MA5_DIR

# Install Delphes.
RUN echo "install delphes" | $MA5_DIR/bin/ma5 -f \
    && echo "set delphes_path $MA5_DIR/tools/delphes" | $MG5_DIR/bin/mg5_aMC

# Set environment variables.
ENV DELPHES_HOME=$MA5_DIR/tools/delphes
ENV MA5_BASE=$MA5_DIR
ENV PATH="$MG5_DIR/bin:$HEPTOOLS_DIR/bin:$MA5_DIR/bin:$MA5_DIR/tools/fastjet/bin:$MA5_DIR/tools/delphes:$MA5_DIR/tools/SampleAnalyzer/ExternalSymLink/Bin:$PATH"
ENV LIBRARY_PATH="$HEPTOOLS_DIR/lhapdf6_py3/lib:$MA5_DIR/tools/fastjet/lib:$MA5_DIR/tools/delphes:$LIBRARY_PATH"
ENV LD_LIBRARY_PATH="$HEPTOOLS_DIR/lhapdf6_py3/lib:$MA5_DIR/tools/fastjet/lib:$MA5_DIR/tools/delphes:$MA5_DIR/tools/SampleAnalyzer/Lib:$MA5_DIR/tools/SampleAnalyzer/ExternalSymLink/Lib:$LD_LIBRARY_PATH"
ENV PYTHONPATH="$HEPTOOLS_DIR/lhapdf6_py3/lib/python3.12/dist-packages:$MA5_DIR/tools/delphes/python:$PYTHONPATH"
ENV CPLUS_INCLUDE_PATH="$MA5_DIR/tools/fastjet/include:$CPLUS_INCLUDE_PATH"
ENV ROOT_INCLUDE_PATH="$MA5_DIR/tools/delphes/external:$ROOT_INCLUDE_PATH"

# Rebuild the SampleAnalyzer static library for MadAnalysis 5.
RUN $MA5_DIR/bin/ma5 -bf \
    && rm $MA5_DIR/.ma5history \
    && touch $DATA_DIR/.ma5history \
    && ln -s $DATA_DIR/.ma5history $MA5_DIR/.ma5history

ARG PYTHIA8_EXAMPLES=$HEPTOOLS_DIR/pythia8/share/Pythia8/examples

FROM mg5 AS mg7-source
SHELL ["/bin/bash", "-o", "pipefail", "-c"]

ARG MG7_URL=https://github.com/MadGraphTeam/MadGraph7/releases/download/v1.0.0/MG7_v1.0.0.tar.gz
ARG MG7_SHA256=7224e75acd71e0672a70c2fd98c89b5e4d8deae0130b6b20fc1c4d7fbb1161f0

RUN wget -q -O mg7.tar.gz "$MG7_URL" \
    && echo "$MG7_SHA256  mg7.tar.gz" | sha256sum -c - \
    && mkdir MG7 \
    && tar -xzf mg7.tar.gz --strip-components=1 -C MG7 \
    && test -x MG7/bin/madgraph

# MG7 looks for MadSpace under madspace/install on both architectures.
FROM mg7-source AS madspace-amd64

RUN python3 -m pip install --no-cache-dir --no-deps --no-compile \
    --only-binary=:all: --target MG7/madspace/install madspace==1.0.0

# MadSpace 1.0.0 has no Linux arm64 wheel. Build the bundled sources.
# cspell:ignore libblas BLAS OPENBLAS
FROM mg7-source AS madspace-arm64

RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    libblas-dev=3.12.* \
    && rm -rf /var/lib/apt/lists/*

# Use the system's shared BLAS. Ubuntu's static libblas.a is not PIC.
RUN CMAKE_BUILD_PARALLEL_LEVEL=2 python3 -m pip install --no-cache-dir --no-deps --no-compile \
    --target MG7/madspace/install \
    -Ccmake.define.ENABLE_OPENBLAS=OFF \
    -Ccmake.define.BLA_PREFER_PKGCONFIG=ON \
    ./MG7/madspace

# Select the local stage for the target architecture.
# hadolint ignore=DL3006
FROM madspace-${TARGETARCH} AS mg7-build

# Fail the build on a MadSpace source mismatch that MG7 only warns about.
RUN source_hash=$(python3 MG7/madspace/source_hash.py) \
    && installed_hash=$(PYTHONPATH=/opt/MG7/madspace/install python3 -B -c 'import madspace; print(madspace.SOURCE_HASH)') \
    && test "$source_hash" = "$installed_hash"

RUN --mount=type=bind,source=scripts/apply-patches.sh,target=/tmp/apply-patches.sh,readonly \
    --mount=type=bind,source=patches/madgraph7,target=/tmp/patches,readonly \
    /tmp/apply-patches.sh /tmp/patches/gridpack-wheel-libraries /opt/MG7 \
    && /tmp/apply-patches.sh /tmp/patches/pythia8-beamstrahlung /opt/MG7 \
    && /tmp/apply-patches.sh /tmp/patches/initialize-process /opt/MG7 \
    && /tmp/apply-patches.sh /tmp/patches/madanalysis5-compatibility /opt/MG7

# Compile MadLoop dependencies in the process output tree. The internal
# mode cannot use Ninja or COLLIER, but MG7 still tries to install them
# under /opt on the first NLO output unless Ninja is disabled.
RUN printf '%s\n' \
    'set auto_update 0' \
    'set output_dependencies internal' \
    'set ninja None' \
    'set collier None' \
    "set lhapdf $HEPTOOLS_DIR/lhapdf6_py3/bin/lhapdf-config" \
    "set pythia8_path $HEPTOOLS_DIR/pythia8" \
    "set hepmc_path $HEPTOOLS_DIR/hepmc" \
    "set delphes_path $DELPHES_HOME" \
    "set madanalysis5_path $MA5_BASE" >/tmp/mg7.cmd \
    && PYTHONDONTWRITEBYTECODE=1 MG7/bin/madgraph /tmp/mg7.cmd \
    && while read -r _ key value; do \
        grep -q "^$key = $value " MG7/input/mg7_configuration.txt \
            || { echo "MG7 did not save $key = $value" >&2; exit 1; }; \
    done </tmp/mg7.cmd \
    && test -x "$PYTHIA8_EXAMPLES/main164"

# MLM matching needs a second main164 for differential jet rates. Build it
# here so that MG7 never has to compile it in MG5's Pythia8 installation.
# cspell:ignore djrs
RUN PYTHONPATH=/opt/MG7:$PYTHONPATH python3 -B - "$HEPTOOLS_DIR/pythia8" <<'PY'
import sys
from madgraph.various.misc import get_pythia8_main164

get_pythia8_main164(sys.argv[1], hepmc_version=2, jet_sample_djrs=True)
PY

# MG7 uses a separate Pythia8 main for beamstrahlung. Only the examples
# Makefile defines HEPMC2_OPTS, so pass it to MG7's makefile explicitly.
# cspell:ignore beamstrahlung mgbstrahl bstrahl DHEPMC
# hadolint ignore=SC2016
RUN make -C MG7/vendor/py8main -f Makefile.mgbstrahl \
    PYTHIA8="$HEPTOOLS_DIR/pythia8" \
    'HEPMC2_OPTS=$(HEPMC2_INCLUDE) $(HEPMC2_LIB) -DHEPMC2' \
    && mv MG7/vendor/py8main/mg5amc_bstrahl "$PYTHIA8_EXAMPLES/"

# Both versions write py3_model.pkl next to the UFO files. Keep MG7's
# models and editable configuration separate from MG5's data.
RUN mkdir MG7/defaults \
    && mv MG7/models MG7/input/mg7_configuration.txt MG7/defaults/ \
    && ln -s /data/mg7/models MG7/models \
    && ln -s /data/mg7/mg7_configuration.txt MG7/input/mg7_configuration.txt

FROM mg5
# Keep MA5's normal behavior for MG5 and the standalone command.
RUN --mount=type=bind,source=scripts/apply-patches.sh,target=/tmp/apply-patches.sh,readonly \
    --mount=type=bind,source=patches/madanalysis5/madgraph7-integration,target=/tmp/patches,readonly \
    /tmp/apply-patches.sh /tmp/patches "$MA5_BASE"

ARG DJR_DIR=$PYTHIA8_EXAMPLES/main164_djr
# MG7 checks the adjacent source for supported jet analysis settings.
COPY --from=mg7-build $DJR_DIR/main164 $DJR_DIR/main164.cc $DJR_DIR/BUILD_STAMP $DJR_DIR/
COPY --from=mg7-build $PYTHIA8_EXAMPLES/mg5amc_bstrahl $PYTHIA8_EXAMPLES/
COPY --from=mg7-build /opt/MG7 /opt/MG7
# MG7 invokes its own bin/madgraph with Python for NLO decay widths.
COPY --chmod=755 scripts/mg7_runtime.py /opt/MG7/mg7_runtime.py
RUN mkdir -p /opt/bin && ln -s /opt/MG7/mg7_runtime.py /opt/bin/madgraph
ENV PATH="$PATH:/opt/bin"

WORKDIR /work
CMD ["/bin/bash"]
