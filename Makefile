SHELL := /bin/bash
include .env
export

PSQL_PRIMARY = docker exec -i -e PGPASSWORD=$(POSTGRES_SUPERUSER_PASSWORD) pg1 psql -h haproxy -p 5000 -U postgres -v ON_ERROR_STOP=1

.PHONY: up down destroy status init psql venv test drill-failover switchover logs

up:            ## build images and start the cluster
	docker compose up -d --build
	@echo "Give it about a minute, then run: make status"

down:          ## stop containers, keep data
	docker compose down

destroy:       ## stop containers and delete all data volumes
	docker compose down -v

status:        ## show Patroni members, roles and lag
	docker exec pg1 patronictl -c /etc/patroni/patroni.yml list || \
	docker exec pg2 patronictl -c /etc/patroni/patroni.yml list

init:          ## create the telemetry database, extensions and the drill role
	$(PSQL_PRIMARY) -d postgres -v drill_password="$(DRILL_PASSWORD)" -f - < sql/000_init.sql

psql:          ## open psql on the current primary
	docker exec -it -e PGPASSWORD=$(POSTGRES_SUPERUSER_PASSWORD) pg1 psql -h haproxy -p 5000 -U postgres -d telemetry

venv:          ## create the Python environment for the drills
	python3 -m venv .venv && .venv/bin/pip install -q -r drills/requirements.txt

test: venv     ## unit tests for the drill's measurement logic
	.venv/bin/pytest -q tests

drill-failover: venv   ## kill the primary under load, measure RTO and RPO
	.venv/bin/python drills/failover_drill.py

switchover:    ## planned, clean handover of the primary role (no kill)
	docker exec pg1 patronictl -c /etc/patroni/patroni.yml switchover --force || \
	docker exec pg2 patronictl -c /etc/patroni/patroni.yml switchover --force

logs:          ## follow the database node logs
	docker compose logs -f pg1 pg2 pg3
