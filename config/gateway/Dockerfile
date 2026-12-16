# The web gateway with Contrast's two settings files built in, so the stack needs no bind mount.
# The gateway reads CSP.conf from the file named by ISC_CSP_CONF_FILE. start.sh waits for the password the instance
# gives the gateway's account at first start, writes it into a private copy of CSP.ini, names that copy in
# ISC_CSP_INI_FILE and starts the gateway.
ARG CONTRAST_GATEWAY_IMAGE=containers.intersystems.com/intersystems/webgateway:2026.1
FROM ${CONTRAST_GATEWAY_IMAGE}
COPY CSP.ini CSP.conf /opt/contrast-gateway/
COPY --chmod=755 start.sh /opt/contrast-gateway/
# A checkout on Windows can give these files CRLF line endings, and a start script ending its first line in a carriage
# return cannot run, so the image keeps them with LF endings whatever the checkout did.
RUN sed -i 's/\r$//' /opt/contrast-gateway/CSP.ini /opt/contrast-gateway/CSP.conf /opt/contrast-gateway/start.sh
# Apache's headers module sets the page's caching and character set in CSP.conf.
RUN a2enmod headers >/dev/null
ENV ISC_CSP_CONF_FILE=/opt/contrast-gateway/CSP.conf
ENTRYPOINT ["/opt/contrast-gateway/start.sh"]
