# The harness's pytest image: the official python:3.12.3-slim, pinned by digest, with one pinned pytest
# and the packages that pytest itself needs, nothing else. The same pytest version goes in .github/workflows/engine.yml.
FROM python:3.12.3-slim@sha256:afc139a0a640942491ec481ad8dda10f2c5b753f5c969393b12480155fe15a63
RUN pip install --no-cache-dir --no-deps --root-user-action=ignore --disable-pip-version-check \
        pytest==9.2.0 iniconfig==2.3.1 packaging==26.4 pluggy==1.7.0 Pygments==2.21.0 \
 && pip check
ENV PYTHONDONTWRITEBYTECODE=1
WORKDIR /src
