.PHONY: app install signing icon clean

app:
	./scripts/build-app.sh

install:
	./scripts/build-app.sh --install

signing:
	./scripts/setup-signing.sh

icon:
	rm -rf build/AppIcon.iconset
	swift scripts/make-icon.swift build/AppIcon.iconset
	iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns

clean:
	rm -rf .build build
