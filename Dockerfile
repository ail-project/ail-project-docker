FROM python:3.12-slim-bookworm AS base
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 \
    PATH="/opt/venv/bin:$PATH" OPENBLAS_NUM_THREADS=1 OMP_NUM_THREADS=1
RUN apt-get update && apt-get install -y --no-install-recommends \
    git graphviz libgl1 libglib2.0-0 libmagic1 libprotobuf32 libzbar0 \
    openssl pgpdump yara && rm -rf /var/lib/apt/lists/*

FROM base AS source
ARG AIL_REVISION=087bdf8c11150211b1c4c889c6d65fcc63a854fa
WORKDIR /opt/ail
RUN git init -q && git remote add origin https://github.com/ail-project/ail-framework.git \
    && git fetch --depth=1 origin "$AIL_REVISION" && git checkout -q FETCH_HEAD \
    && test "$(git rev-parse HEAD)" = "$AIL_REVISION" \
    && git submodule update --init --recursive --depth 1 \
    && rm -rf .git && find . -name .git -type f -delete

# AIL sync uses the legacy websockets server API. Use CPU wheels for the image modules.
FROM base AS dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential libprotobuf-dev protobuf-compiler && python -m venv /opt/venv
RUN --mount=type=cache,target=/root/.cache/pip \
    pip install --index-url https://download.pytorch.org/whl/cpu torch torchvision
COPY --from=source /opt/ail/requirements.txt .
RUN --mount=type=cache,target=/root/.cache/pip \
    sed -i -e '/^git+https:\/\/github.com\/MISP\/PyTaxonomies/s/$/@e4c7a883954eaba0e97c1c7de36bf9545acb767f/' \
           -e '/^git+https:\/\/github.com\/MISP\/PyMISPGalaxies/s/$/@01e9d6c169defb112c4bbedfe2f15016fbe4e522/' \
           -e '/^git+https:\/\/github.com\/ail-project\/demoji/s/$/@66165c71e26bb647fe4c7caa5f9063ed02807f18/' \
           -e '/^pybgpranking$/d' requirements.txt \
    && pip install -r requirements.txt py-tlsh gunicorn supervisor 'setuptools<81' 'websockets==13.1' \
        'git+https://github.com/D4-project/BGP-Ranking.git@7e698f87366e6f99b4d0d11852737db28e3ddc62#subdirectory=client' \
    && pip check

FROM base AS assets
RUN apt-get update && apt-get install -y --no-install-recommends curl
WORKDIR /build
COPY assets/ ./
RUN sh install.sh

FROM source AS runtime
ENV AIL_HOME=/var/lib/ail AIL_BIN=/opt/ail/bin AIL_FLASK=/opt/ail/var/www \
    HOME=/var/lib/ail NLTK_DATA=/opt/nltk_data
COPY --from=assets /build/output/ /opt/
COPY --chmod=755 docker/ /opt/docker/
# Match the UID in the Kvrocks image for the read-only configuration handoff.
# Only state lives on the volume. The code and bundled rules stay in the image.
RUN groupadd --system --gid 999 ail && useradd --system --uid 999 --gid ail --home-dir "$AIL_HOME" ail \
    && mkdir -p /etc/ail-kv "$AIL_HOME" && cd "$AIL_HOME" \
    && mkdir PASTES logs temp doc json custom-rules submitted \
    && ln -s /opt/ail/bin /opt/ail/files /opt/ail/var /opt/ail/configs . \
    && ln -s "$AIL_HOME/core.cfg" configs/core.cfg \
    && ln -s "$AIL_HOME/custom-rules" bin/trackers/yara/custom-rules \
    && ln -s "$AIL_HOME/json" var/www/static/json \
    && ln -s "$AIL_HOME/doc/ail_queues.svg" var/www/static/image/ail_queues.svg \
    && ln -s "$AIL_HOME/submitted" var/www/submitted \
    && ln -s ail.png var/www/static/image/AIL.png \
    && ln -s "$AIL_HOME/server.crt" "$AIL_HOME/server.key" var/www/ \
    && chown -R ail:ail "$AIL_HOME" /etc/ail-kv /opt/ail/configs/d4client_passiveDNS_conf
USER ail

FROM runtime AS ail
COPY --from=dependencies /opt/venv /opt/venv
