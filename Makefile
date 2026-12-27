CC     ?= cc
CFLAGS ?= -O2 -Wall -Wextra

.PHONY: all boot check clean
all: sushi boot.sh

sushi: sushi.c
	$(CC) $(CFLAGS) -o $@ $< -lm

# boot.sh is boot.sh.in with sushi.c embedded, so the two can never drift apart
boot.sh: boot.sh.in sushi.c
	sed -e '/^@SUSHI_C@$$/{r sushi.c' -e 'd}' boot.sh.in > $@
	chmod +x $@

boot: boot.sh

check: sushi boot.sh
	shellcheck -x packages/build.sh packages/check-deps.sh packages/sushi-release/sushi-brand iso/build.sh install.sh boot.sh.in lib/common.sh lib/hw.sh lib/secureboot.sh tests/hw-test.sh bin/sushi base/dell-aio-osd/sushi-dell-aio-osd */provision.sh
	@for f in iso/build.sh install.sh boot.sh lib/common.sh lib/hw.sh lib/secureboot.sh bin/sushi */provision.sh; do bash -n $$f || exit 1; done
	packages/check-deps.sh
	tests/hw-test.sh
	@for f in packages/*/PKGBUILD; do bash -n $$f || exit 1; done
	@echo "ok"

clean:
	rm -f sushi

# Build the live ISO (needs root, an Arch host and `archiso`)
iso:
	sudo iso/build.sh
.PHONY: iso

# Build all packages into ./repo (run as a normal user on Arch)
packages:
	packages/build.sh
.PHONY: packages
