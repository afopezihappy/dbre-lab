# A database server for restore tests: the same CentOS, PostgreSQL, TimescaleDB and pgBackRest as the lab servers.
# The same system matters: another C library sorts text differently, and then good indexes look broken.
FROM quay.io/centos/centos:stream9
ARG PG_VERSION TIMESCALEDB_VERSION PGBACKREST_VERSION
COPY repos.repo /etc/yum.repos.d/lab.repo
RUN dnf install -y -q epel-release \
 && dnf install -y -q --enablerepo=crb "postgresql16-server-$PG_VERSION" "postgresql16-contrib-$PG_VERSION" \
      "timescaledb-2-loader-postgresql-16-$TIMESCALEDB_VERSION" "timescaledb-2-postgresql-16-$TIMESCALEDB_VERSION" \
      "pgbackrest-$PGBACKREST_VERSION" \
 && dnf clean all && install -d -o postgres -g postgres -m 700 /restore
USER postgres
ENV PATH=/usr/pgsql-16/bin:/usr/bin:/bin PGHOST=/tmp
CMD ["sleep", "infinity"]
