FROM scratch
ARG VERSION=25.12.7-2026122401-clean
LABEL org.opencontainers.image.title="iStoreOS" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.source="https://github.com/istoreos/istoreos"
ADD rootfs.tar.gz /
COPY files/ /
CMD ["/sbin/init"]
