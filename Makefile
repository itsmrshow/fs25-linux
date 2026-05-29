.PHONY: init preseed build up down restart logs shell update validate verify backup

init:
	./fs25ctl.sh init

preseed:
	./fs25ctl.sh preseed

build:
	./fs25ctl.sh build

up:
	./fs25ctl.sh up

down:
	./fs25ctl.sh down

restart:
	./fs25ctl.sh restart

logs:
	./fs25ctl.sh logs

shell:
	./fs25ctl.sh shell

update:
	./fs25ctl.sh update

validate:
	./fs25ctl.sh validate

verify:
	./fs25ctl.sh verify

backup:
	./fs25ctl.sh backup
