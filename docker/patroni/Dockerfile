# PostgreSQL 16 + TimescaleDB (community edition) + Patroni + pgBackRest
FROM postgres:16.16-bookworm@sha256:13549a9e842d6c688c77087e518976f54fa998fb961eeb642e9f86ff0af27caa

ARG PGBACKREST_VERSION=2.60.2-1.pgdg12+1
ARG TIMESCALEDB_VERSION=2.32.3~debian12-1616
ARG PATRONI_VERSION=4.1.6
ARG PSYCOPG_VERSION=3.3.11

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates gnupg lsb-release \
      python3 python3-venv "pgbackrest=${PGBACKREST_VERSION}" \
 && echo "deb https://packagecloud.io/timescale/timescaledb/debian/ $(lsb_release -cs) main" \
      > /etc/apt/sources.list.d/timescaledb.list \
 && curl -fsSL https://packagecloud.io/timescale/timescaledb/gpgkey \
      | gpg --dearmor -o /etc/apt/trusted.gpg.d/timescaledb.gpg \
 && apt-get update \
 && apt-get install -y --no-install-recommends "timescaledb-2-postgresql-16=${TIMESCALEDB_VERSION}" \
      "timescaledb-2-loader-postgresql-16=${TIMESCALEDB_VERSION}" \
 && python3 -m venv /opt/patroni \
 && /opt/patroni/bin/pip install --no-cache-dir "patroni[etcd3]==${PATRONI_VERSION}" "psycopg[binary]==${PSYCOPG_VERSION}" \
 && ln -s /opt/patroni/bin/patronictl /usr/local/bin/patronictl \
 && rm -rf /var/lib/apt/lists/*

COPY patroni.yml /etc/patroni/patroni.yml
RUN mkdir -p /var/lib/postgresql/data && chown -R postgres:postgres /var/lib/postgresql /etc/patroni

USER postgres
EXPOSE 5432 8008
ENTRYPOINT ["/opt/patroni/bin/patroni", "/etc/patroni/patroni.yml"]
