.PHONY: app install signing clean

app:
	./scripts/build-app.sh

install:
	./scripts/build-app.sh --install

signing:
	./scripts/setup-signing.sh

clean:
	rm -rf .build build
