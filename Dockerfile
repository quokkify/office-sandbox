FROM debian:trixie-slim@sha256:8aa5a7bf5a1955bddbe7d74fcdd0b91ab30e74362a8b73af672b0481b35b44a0 AS core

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
