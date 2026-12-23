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
	shellcheck -x install.sh boot.sh.in lib/common.sh bin/sushi */provision.sh
	@for f in install.sh boot.sh lib/common.sh bin/sushi */provision.sh; do bash -n $$f || exit 1; done
	@echo "ok"

clean:
	rm -f sushi
