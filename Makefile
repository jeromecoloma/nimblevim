test:
	@set -e; for t in tests/*.lua; do nvim --headless --clean -l $$t; done

.PHONY: test
