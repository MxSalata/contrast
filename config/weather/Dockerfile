# The weather container: nginx serving the recorded humidity, data/weather/fixture.json, on Contrast's own Compose
# network at http://weather/fixture.json, so the readings reach the instance from outside it. The recording and the
# server block are built in, so the stack needs no bind mount. The base is named by its index digest, which covers
# both arm64 and amd64; a network that blocks Docker Hub can name a mirror of the same digest in
# CONTRAST_WEATHER_IMAGE.
ARG CONTRAST_WEATHER_IMAGE=nginx:1.30.8@sha256:755983e0e0e568e4c86297cc91485d7a6f9fb73e42d8a19cdba3eac9e8b8cfc9
FROM ${CONTRAST_WEATHER_IMAGE}
COPY data/weather/fixture.json /srv/weather/fixture.json
COPY config/weather/weather.conf /etc/nginx/conf.d/default.conf
# A checkout on Windows can give the server block CRLF line endings; the image keeps it with LF endings.
RUN sed -i 's/\r$//' /etc/nginx/conf.d/default.conf
