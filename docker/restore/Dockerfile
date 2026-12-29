# A database server for restore tests: the same CentOS, PostgreSQL, TimescaleDB and pgBackRest as the lab servers.
# The same system matters: another C library sorts text differently, and then good indexes look broken.
FROM quay.io/centos/centos:stream9
ARG PG_VERSION TIMESCALEDB_VERSION PGBACKREST_VERSION
COPY repos.repo /etc/yum.repos.d/lab.repo
# Only encrypted downloads: the Jenkins worker may use only port 443.
# The language files must be there too: without en_US.UTF-8 the restored database does not start.
RUN sed -i 's/protocol=https,http/protocol=https/' /etc/yum.repos.d/*.repo && dnf install -y -q epel-release glibc-langpack-en \
 && sed -i '/^metalink=/ { /protocol=/! s/$/\&protocol=https/ }' /etc/yum.repos.d/epel*.repo && dnf install -y -q --enablerepo=crb "postgresql16-server-$PG_VERSION" "postgresql16-contrib-$PG_VERSION" \
      "timescaledb-2-loader-postgresql-16-$TIMESCALEDB_VERSION" "timescaledb-2-postgresql-16-$TIMESCALEDB_VERSION" \
      "pgbackrest-$PGBACKREST_VERSION" \
 && dnf clean all && install -d -o postgres -g postgres -m 700 /restore
USER postgres
ENV PATH=/usr/pgsql-16/bin:/usr/bin:/bin PGHOST=/tmp
CMD ["sleep", "infinity"]
