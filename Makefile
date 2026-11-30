test:
	@set -e; for t in tests/*.lua; do nvim --headless --clean -l $$t; done

test-e2e:
	@tests/e2e/run.sh $(filter-out tests/e2e/helper.lua,$(wildcard tests/e2e/*.lua))

test-linux:
	@tests/linux/run.sh

.PHONY: test test-e2e test-linux
