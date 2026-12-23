################################################################################
# File       : Makefile
# Author(s)  : Sayyid Amirreza Sayyid Torabi <sayyidtorabi@gmail.com>
# Created    : 2026-12-23
# Description:
#   Entry points: check, prepare, repro, clean.
#
# Revisions:
#   2026-12-23 - Initial release (Sayyid Amirreza Sayyid Torabi)
################################################################################
JOBS ?= $(shell nproc)
TIMEOUT ?= 1800
CHECK ?=

.PHONY: check prepare clean

check: prepare
	python3 run.py -j $(JOBS) --timeout $(TIMEOUT) $(CHECK)

prepare:
	python3 prepare.py

clean:
	rm -rf build

.PHONY: repro
repro:
	python3 repro/repro.py
