ARG SDK_IMAGE
FROM ${SDK_IMAGE}

USER root
ADD --checksum=sha256:174b28eaedab04ef98bf14ee72d24122d14f66fcde618c76028b61d9f88fff91 https://go.dev/dl/go1.27.5.linux-amd64.tar.gz /tmp/go.tar.gz
RUN tar -C /usr/local -xzf /tmp/go.tar.gz && rm /tmp/go.tar.gz
USER ntl
ENV PATH=/usr/local/go/bin:$PATH
