# EasyWisper — build the SwiftPM binary and assemble a runnable .app bundle.
# Full Xcode is required (for the macOS SDK). We point at it explicitly so the
# build works even if `xcode-select` still points at the Command Line Tools.

export DEVELOPER_DIR := /Applications/Xcode.app/Contents/Developer

APP        := EasyWisper.app
BUNDLE_ID  := com.easywisper.EasyWisper
CONFIG     := release
BIN_NAME   := EasyWisper

.PHONY: all build app run debug-run clean

all: app

## Compile the executable with SwiftPM (release).
build:
	swift build -c $(CONFIG)

## Assemble EasyWisper.app with Info.plist and an ad-hoc code signature.
app: build
	@BIN_PATH="$$(swift build -c $(CONFIG) --show-bin-path)/$(BIN_NAME)"; \
	rm -rf "$(APP)"; \
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources"; \
	cp "$$BIN_PATH" "$(APP)/Contents/MacOS/$(BIN_NAME)"; \
	cp Resources/Info.plist "$(APP)/Contents/Info.plist"; \
	printf 'APPL????' > "$(APP)/Contents/PkgInfo"; \
	codesign --force --sign - --identifier "$(BUNDLE_ID)" "$(APP)" >/dev/null 2>&1 || \
	  codesign --force --sign - "$(APP)"; \
	echo "Built $(APP)"

## Launch via LaunchServices (best for permission prompts). Icon appears in the menu bar.
run: app
	open "$(APP)"

## Run the inner binary directly so logs stream to the terminal (for debugging).
debug-run: app
	"./$(APP)/Contents/MacOS/$(BIN_NAME)"

clean:
	rm -rf "$(APP)" .build
