# rayeval — common tasks. `make` (or `make help`) lists them.

.DEFAULT_GOAL := help
.PHONY: help build test test-native check fmt demo clean

DEMO_PORT ?= 47811

help: ## List the targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "} {printf "  %-12s %s\n", $$1, $$2}'

build: ## The native binary, ./rayeval
	rm -f rayeval
	ray build --native --release -o rayeval src/main.ray

test: ## Tests on the VM (against the rule-based fake model)
	ray test

test-native: ## The same tests as native binaries
	ray test --native

check: ## Type-check, also for the native backend
	ray check --native src/main.ray

fmt: ## Format the sources
	ray fmt -w src tests

demo: build ## The demo suite against the fake model (port $(DEMO_PORT); it stops when the run ends)
	@./rayeval fake examples/rules.json $(DEMO_PORT) & pid=$$!; sleep 1; \
	./rayeval run examples/demo.toml --md demo-report.md; status=$$?; \
	[ -n "$$pid" ] && kill "$$pid"; exit $$status

clean: ## Remove the binary and the demo report
	rm -f rayeval demo-report.md
