SWIFTC = xcrun swiftc -swift-version 6
CORE = Sources/Dialogue.swift Sources/Page.swift
APP = .build/Koma.app
CONTENTS = $(APP)/Contents
RUNTIME = .build/Runtime
VOICE_SOURCE ?= $(HOME)/Applications/Koma.app/Contents
HEADERS = $(addprefix .build/include/,onnxruntime_c_api.h onnxruntime_cxx_api.h onnxruntime_cxx_inline.h onnxruntime_float16.h speak_lib.h)
BRIDGE = -import-objc-header Sources/VoiceSession.h .build/VoiceSession.o $(RUNTIME)/Frameworks/*.dylib -lc++ -Xlinker -rpath -Xlinker

app: $(CONTENTS)/MacOS/Koma

.build/include/onnxruntime_%.h:
	@mkdir -p $(@D)
	curl -fsSL https://raw.githubusercontent.com/microsoft/onnxruntime/v1.22.0/include/onnxruntime/core/session/$(@F) -o $@

.build/include/speak_lib.h:
	@mkdir -p $(@D)
	curl -fsSL https://raw.githubusercontent.com/espeak-ng/espeak-ng/1.52.0/src/include/espeak-ng/speak_lib.h -o $@

$(RUNTIME)/Voice/kokoro.onnx:
	ditto "$(VOICE_SOURCE)/Frameworks" $(RUNTIME)/Frameworks
	ditto "$(VOICE_SOURCE)/Resources/Voice" $(RUNTIME)/Voice

.build/VoiceSession.o: Sources/VoiceSession.mm Sources/VoiceSession.h $(HEADERS)
	xcrun clang++ -fobjc-arc -O2 -std=c++17 -I.build/include -c $< -o $@

$(CONTENTS)/MacOS/Koma: Sources/*.swift Resources/* Info.plist Makefile .build/VoiceSession.o $(RUNTIME)/Voice/kokoro.onnx
	@mkdir -p $(CONTENTS)/MacOS $(CONTENTS)/Resources
	$(SWIFTC) -O Sources/*.swift $(BRIDGE) @executable_path/../Frameworks -o $@
	cp Info.plist $(CONTENTS)
	cp Resources/* $(CONTENTS)/Resources
	ditto $(RUNTIME)/Frameworks $(CONTENTS)/Frameworks
	ditto $(RUNTIME)/Voice $(CONTENTS)/Resources/Voice
	codesign --force --sign - $(CONTENTS)/Frameworks/*.dylib
	codesign --force --sign - $(APP)

test: .build/VoiceSession.o $(RUNTIME)/Voice/kokoro.onnx
	$(SWIFTC) $(CORE) Tests/main.swift -o .build/tests
	.build/tests
	$(SWIFTC) Tests/Voice.swift $(BRIDGE) @executable_path/Runtime/Frameworks -o .build/voices
	.build/voices

.PHONY: app test
.DELETE_ON_ERROR:
