SWIFTC = xcrun swiftc -swift-version 6
CORE = Sources/Dialogue.swift Sources/Page.swift
APP = .build/Koma.app
CONTENTS = $(APP)/Contents

app: $(CONTENTS)/MacOS/Koma

$(CONTENTS)/MacOS/Koma: Sources/*.swift Resources/* Info.plist Makefile
	@mkdir -p $(CONTENTS)/MacOS $(CONTENTS)/Resources
	$(SWIFTC) -O Sources/*.swift -o $@
	cp Info.plist $(CONTENTS)
	cp Resources/* $(CONTENTS)/Resources
	codesign --force --sign - $(APP)

test:
	@mkdir -p .build
	$(SWIFTC) $(CORE) Tests/main.swift -o .build/tests
	.build/tests

.PHONY: app test
