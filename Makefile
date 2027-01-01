.PHONY: engines app test install

engines:
	./scripts/engines.sh

app:
	./scripts/app.sh

test:
	swift test

install: app
	@! pgrep -xq Ehki || { echo 'Quit Ehki first.'; exit 1; }
	rm -rf "/Applications/Ehki.app"
	ditto build/Ehki.app "/Applications/Ehki.app"
