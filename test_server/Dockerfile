# A deliberately small, fully-controlled Samba server for the section 10.3
# test matrix.
#
# Built from Debian's `samba` package rather than one of the ready-made Samba
# images the spec suggests, for two reasons:
#
#  1. `server signing` is a global Samba parameter, so the matrix needs two
#     servers with different globals -- which means hand-written smb.conf
#     files rather than an image's own config DSL.
#  2. It keeps the test server reproducible: the config in this repo is
#     exactly what smbd reads, with no generation step in between.
FROM debian:trixie-slim

RUN apt-get update \
 && apt-get install -y --no-install-recommends samba samba-common-bin \
 && rm -rf /var/lib/apt/lists/*

COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 445
ENTRYPOINT ["/usr/local/bin/entrypoint.sh"]
