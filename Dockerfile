FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS core

# The system Python is marked externally managed (PEP 668) and ships without pip,
# so libraries go into a venv.
RUN apt-get update \
    && apt-get install -y --no-install-recommends python3 python3-venv \
    && rm -rf /var/lib/apt/lists/*
COPY requirements.txt /tmp/requirements.txt
RUN python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir -r /tmp/requirements.txt \
    && rm /tmp/requirements.txt
ENV PATH=/opt/venv/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

FROM core AS office

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libreoffice-calc-nogui libreoffice-writer-nogui libreoffice-impress-nogui \
        fonts-liberation fonts-crosextra-carlito fonts-crosextra-caladea fonts-dejavu-core \
        poppler-utils \
    && rm -rf /var/lib/apt/lists/*
COPY rootfs/ /

LABEL org.quokkify.office-sandbox.contract="1"
ENV HOME=/tmp
WORKDIR /data
USER 65534:65534
