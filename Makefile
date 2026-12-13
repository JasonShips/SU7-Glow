CC := clang
FLAGS := -std=c11 -D_POSIX_C_SOURCE=200809L -Wall -Wextra -Werror
SAN := -fsanitize=address,undefined
SUITES := design/bench/test fx/multi/test lan/glow/test lan/bench/test_runtime lan/power/test_runtime lan/studio/test lan/persist/test lan/six/test lan/flex/test lan/refresh/test lan/power_filter/test

.PHONY: test demo integration ios check
test:
	@set -e; mkdir -p .build; for suite in $(SUITES); do \
		echo "==> $$suite"; \
		$(CC) $(FLAGS) $(SAN) "$$suite.c" -o .build/test; \
		.build/test; \
	done

demo:
	@mkdir -p .build
	$(CC) $(FLAGS) lan/power_filter/loopback.c -o .build/glow
	@.build/glow

integration:
	@bash scripts/integration.sh

ios:
	xcodebuild -project mobile/Glow.xcodeproj -scheme Glow -configuration Debug \
		-destination 'generic/platform=iOS Simulator' -derivedDataPath "$(CURDIR)/.build/DerivedData" \
		CODE_SIGNING_ALLOWED=NO build

check: test integration ios
