.PHONY: run-app phone ios android

# Debug, keys from frontend/.dart_defines.json.
run-app:
	cd frontend && flutter run --dart-define-from-file=.dart_defines.json

# Your phone and the stores: learnfromdata/shared/release, next to this repo.
RELEASE ?= ../learnfromdata/shared/release/release

phone ios android:
	cd frontend && $(abspath $(RELEASE)) $@
