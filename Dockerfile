FROM ubuntu:22.04

LABEL org.opencontainers.image.source="https://github.com/tusharnangare31/wiscow" \
      org.opencontainers.image.description="Wisecow fortune + cowsay HTTP server"

ENV DEBIAN_FRONTEND=noninteractive \
    PATH="/usr/games:${PATH}"

# fortune + cowsay are the app's prerequisites; netcat-openbsd provides `nc -lN`
RUN apt-get update \
 && apt-get install -y --no-install-recommends fortune-mod fortunes-min cowsay netcat-openbsd \
 && rm -rf /var/lib/apt/lists/*

# Run as an unprivileged user (the script creates a FIFO in its working dir)
RUN useradd --create-home --uid 10001 --shell /usr/sbin/nologin wisecow
WORKDIR /home/wisecow
COPY --chown=wisecow:wisecow wisecow.sh .
RUN chmod +x wisecow.sh

USER 10001
EXPOSE 4499
CMD ["./wisecow.sh"]
