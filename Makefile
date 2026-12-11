.PHONY: build-daemon cli install-cli test-daemon check-ipc test app clean

build-daemon:
	@mkdir -p build
	cd daemon && CGO_ENABLED=0 go build -o ../build/nestra-daemon ./cmd/nestra-daemon
	@cp build/nestra-daemon build/nestra

cli: build-daemon
	@echo "CLI ready at build/nestra (run 'make install-cli' to link onto PATH)"

install-cli: build-daemon
	@mkdir -p "$$HOME/.local/bin"
	@ln -sf "$$(pwd)/build/nestra" "$$HOME/.local/bin/nestra"
	@echo "Installed nestra CLI -> $$HOME/.local/bin/nestra"

test-daemon:
	cd daemon && CGO_ENABLED=0 go test -v ./...

check-ipc:
	python3 scripts/verify_ipc_contract.py

test: build-daemon check-ipc test-daemon
	swift test

app:
	@chmod +x scripts/bundle.sh
	./scripts/bundle.sh debug

clean:
	rm -rf build .build
