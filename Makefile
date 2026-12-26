APP      := build/SeeScreen.app
APPS_DIR := $(HOME)/Applications
BIN_DIR  := $(HOME)/.local/bin
SKILL    := $(HOME)/.claude/skills/see-screen
# A stable identity keeps the Screen Recording permission across rebuilds.
# Falls back to ad-hoc ("-"), where macOS asks again after every build.
IDENTITY ?= $(shell security find-identity -v -p codesigning | awk '/Apple Development/ {print $$2; exit}')

.PHONY: app test run install clean tools tools_update

app:
	swift build -c release
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp Resources/Info.plist $(APP)/Contents/
	cp .build/release/see-screen $(APP)/Contents/MacOS/
	codesign --force --sign "$(or $(IDENTITY),-)" $(APP)

test:
	swift test
	Tests/watch-e2e.sh

run: app
	open $(APP)

install: app
	-pkill -f 'SeeScreen.app/Contents/MacOS/see-screen$$' && sleep 1 # restart the app, but leave waiting agents alone
	mkdir -p $(APPS_DIR) $(BIN_DIR) $(SKILL)
	rm -rf $(APPS_DIR)/SeeScreen.app
	cp -R $(APP) $(APPS_DIR)/
	ln -sf $(APPS_DIR)/SeeScreen.app/Contents/MacOS/see-screen $(BIN_DIR)/see-screen
	cp skill/SKILL.md $(SKILL)/
	open $(APPS_DIR)/SeeScreen.app

clean:
	rm -rf .build build

AST_CHECK = command -v ast >/dev/null || { echo "ast is not installed, see https://epatel.github.io/ai-setup-tool/"; exit 1; }

# Agent tools that ast copied into the project
tools:
	@$(AST_CHECK)
	ast status

tools_update:
	@$(AST_CHECK)
	ast update
	git diff --stat
