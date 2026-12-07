.PHONY: release patch minor major beta secrets run-app phone ios android

# Debug, keys from frontend/.dart_defines.json.
run-app:
	cd frontend && flutter run --dart-define-from-file=.dart_defines.json

# Your phone and the stores: learnfromdata/shared/deploy, next to this repo.
DEPLOY ?= ../learnfromdata/shared/deploy/deploy

phone ios android:
	cd frontend && $(abspath $(DEPLOY)) $@

# make release [patch|minor|major] [beta]: bump, tag and push; GitHub Actions then releases it.
release:
	cd frontend && $(abspath $(DEPLOY)) bump $(filter patch minor major beta,$(MAKECMDGOALS))

patch minor major beta:
	@:

# The release secrets on GitHub, from files on this Mac (learnfromdata shared/deploy/README.md).
secrets:
	cd frontend && $(abspath $(DEPLOY)) secrets
