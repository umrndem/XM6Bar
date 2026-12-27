CFLAGS = -fobjc-arc -Wall -Wextra -O2
LIBS = -framework Foundation -framework IOBluetooth -Wl,-sectcreate,__TEXT,__info_plist,AppInfo.plist

xm6: Makefile xm6.m display.h reader.h discovery.h frame.h requests.h wear.h share.h AppInfo.plist
	clang -arch arm64 -arch x86_64 -mmacosx-version-min=13.0 $(CFLAGS) xm6.m $(LIBS) -o $@
	codesign --force --sign - $@

.PHONY: test
test: xm6
	clang $(CFLAGS) -Wno-unused-function test_sensor.m $(LIBS) -o test_sensor
	./test_sensor
	python3 test_terminal.py

.PHONY: menu install-user check-menu
menu: xm6
	./build-menu.sh
	clang -fobjc-arc -framework Foundation inspect.m -o build/inspect

install-user: export PATH := /usr/bin:/bin:/usr/sbin:/sbin
install-user: menu
	./install.sh

check-menu: menu
	for test in eq modes frame controls transactions drag discovery; do \
	    clang $(CFLAGS) -Wno-unused-function test_$$test.m -framework Foundation -framework IOBluetooth -o build/test-$$test && build/test-$$test || exit 1; \
	done
	for test in panel icon profiles session window preview; do \
		clang $(CFLAGS) -fblocks test_$$test.m -framework AppKit -framework CoreBluetooth -framework IOBluetooth -framework QuartzCore -o build/test-$$test && build/test-$$test || exit 1; \
	done
