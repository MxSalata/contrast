# Contrast's image: the product image with the module, its data and the first-start scripts copied in.
# Nothing is installed into IRIS here; scripts/first-start.sh does that once IRIS is running.
ARG CONTRAST_IMAGE=containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3
FROM ${CONTRAST_IMAGE}

USER root
RUN mkdir -p /durable /opt/contrast/app /opt/contrast/scripts \
 && chown 51773:51773 /durable && chmod 750 /durable

# The contest's 17 data files are not in the repository: this step downloads them from the organisers' repository at a
# fixed commit and keeps each only when its SHA-256 matches data/dataset/SHA256SUMS. Files already placed in
# data/dataset/ that match are used and nothing is downloaded for them. Only the fetcher and that folder come before
# it, so a change to the code never downloads again. timeout ends the step after 10 minutes whatever it waits on, and
# the fetcher then prints the line that says so.
COPY --chown=irisowner:irisowner python/contrast_dataset/ /opt/contrast/app/python/contrast_dataset/
COPY --chown=irisowner:irisowner data/dataset/ /opt/contrast/app/data/dataset/
USER irisowner
RUN timeout 600 /usr/irissys/bin/irispython -I -u /opt/contrast/app/python/contrast_dataset/fetch.py /opt/contrast/app/data/dataset \
 || { status=$?; [ "$status" != 124 ] || /usr/irissys/bin/irispython -I /opt/contrast/app/python/contrast_dataset/fetch.py /opt/contrast/app/data/dataset --stopped-after 600; exit "$status"; }
USER root

# The module's part, read by the install at first start.
COPY --chown=irisowner:irisowner module.xml /opt/contrast/app/
COPY --chown=irisowner:irisowner src/ /opt/contrast/app/src/
COPY --chown=irisowner:irisowner preload/ /opt/contrast/app/preload/
COPY --chown=irisowner:irisowner late/ /opt/contrast/app/late/
COPY --chown=irisowner:irisowner python/contrast_engine/ /opt/contrast/app/python/contrast_engine/
COPY --chown=irisowner:irisowner web/dist/ /opt/contrast/app/web/dist/
COPY --chown=irisowner:irisowner data/weather/ /opt/contrast/app/data/weather/
COPY --chown=irisowner:irisowner config/kpi/ /opt/contrast/app/config/kpi/
# The API's description, which the instance serves as JSON at /contrast/api/v1/openapi.json.
COPY --chown=irisowner:irisowner docs/api/openapi.yaml /opt/contrast/app/docs/api/openapi.yaml
COPY --chown=irisowner:irisowner vendor/ipm/ /opt/contrast/app/vendor/ipm/
# The core suite of unit tests, which zpm "test contrast -only" runs on the started instance; the start does not load it.
COPY --chown=irisowner:irisowner tests/core/ /opt/contrast/app/tests/core/

# The first-start runner and its stage scripts.
COPY --chown=irisowner:irisowner --chmod=755 scripts/first-start.sh /opt/contrast/scripts/
COPY --chown=irisowner:irisowner scripts/stages/ /opt/contrast/scripts/stages/
# A checkout on Windows can give the scripts CRLF line endings, which stop them running, so any script holding a carriage
# return gets LF endings here (sed keeps its owner and mode). On an LF checkout this changes no file.
RUN grep -rlZ "$(printf '\r')" /opt/contrast/scripts | xargs -0r sed -i 's/\r$//'
# A digest of the application's folder, written once here: at each later start, stage code compares it with the one
# recorded when the stage last ended done, and loads the application again when they differ, so a start after git
# pull runs the new code with the data kept. Built from cached layers, an unchanged tree gives the same digest.
RUN /opt/contrast/scripts/first-start.sh --digest >/opt/contrast/build-digest

# The commit and the tag this image was built from, for the health answer and "How this was calculated". Given as build
# arguments, they are used as they are; left empty, they are read from the checkout's .git folder, which this one step
# mounts read only from the build context (.dockerignore lets in only its HEAD and refs) and which never reaches the
# image. A copy with no .git folder and no arguments records none, and the page then says so. They come last, so a new
# commit builds only this step again, and outside the application's folder, so its digest stays the tree's own.
ARG CONTRAST_BUILD_COMMIT=
ARG CONTRAST_BUILD_TAG=
RUN --mount=type=bind,target=/tmp/contrast-checkout,readonly \
    /opt/contrast/scripts/first-start.sh --built-from /tmp/contrast-checkout >/opt/contrast/built-from.json

USER irisowner
# The image's own entrypoint starts IRIS, then runs the first-start runner once IRIS is up, at every start.
# The entrypoint stops IRIS when that command exits non-zero or writes to standard error, so the runner's errors go to
# standard output and its exit status is not passed on: a stage that fails leaves IRIS running with the health check
# failing, and its progress line says what failed.
# The entrypoint holds back what the command prints until it ends, so the runner writes straight to the container's
# output (the output of process 1) instead: each progress line reaches docker compose logs contrast as it is written.
# Where that output cannot be opened, the runner's lines go through the entrypoint as before.
CMD ["--after", "out=/proc/1/fd/1; [ -w $out ] || out=/dev/stdout; /opt/contrast/scripts/first-start.sh >$out 2>&1 || true"]
