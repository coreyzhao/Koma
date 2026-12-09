SWIFTC = xcrun swiftc -swift-version 6
CORE = Sources/Dialogue.swift Sources/Page.swift

test:
	@mkdir -p .build
	$(SWIFTC) $(CORE) Tests/main.swift -o .build/tests
	.build/tests

.PHONY: test
