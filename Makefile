.PHONY: engines app test install release phone

engines:
	./scripts/engines.sh

app:
	./scripts/app.sh

phone:
	./Phone/build.sh simulator

test:
	swift test
	/usr/bin/python3 -B scripts/check_icloud_test.py
	/usr/bin/python3 -B Phone/strings.py

install: app
	@! pgrep -xq Ehki || { echo 'Quit Ehki first.'; exit 1; }
	rm -rf "/Applications/Ehki.app"
	ditto build/Ehki.app "/Applications/Ehki.app"

release:
	@TEAM="$(TEAM)" PROFILE="$(PROFILE)" VERSION="$(VERSION)" ICLOUD="$(ICLOUD)" DRY_RUN="$(DRY_RUN)" TIMESTAMP="$(TIMESTAMP)" ./scripts/release.sh
