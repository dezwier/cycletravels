.PHONY: release patch minor major beta secrets shared status promote rollback run-app phone ios android

# Debug, keys from frontend/.dart_defines.json.
run-app:
	cd frontend && flutter run --dart-define-from-file=.dart_defines.json

# Your phone and the stores: learnfromdata/shared/deploy, next to this repo.
DEPLOY ?= ../learnfromdata/shared/deploy/deploy

# In `make release ios|android` those words pick the store; they don't build.
phone ios android:
	$(if $(filter release,$(MAKECMDGOALS)),@:,cd frontend && $(abspath $(DEPLOY)) $@)

# make release [patch|minor|major] [ios|android] [beta]: bump, tag and push; GitHub Actions then releases it
# (to both stores, or only the one named).
release:
	cd frontend && $(abspath $(DEPLOY)) bump $(filter patch minor major ios android beta,$(MAKECMDGOALS))

patch minor major beta:
	@:

# The release secrets on GitHub, from files on this Mac (learnfromdata shared/deploy/README.md).
secrets:
	cd frontend && $(abspath $(DEPLOY)) secrets

# Every learnfromdata package on one commit, the latest on GitHub (learnfromdata shared/deploy/README.md);
# make shared status: the commits in use.
shared:
	$(abspath $(DEPLOY)) shared $(filter status,$(MAKECMDGOALS))

# Backend to production: Railway's production environment deploys the production branch, not main
# (learnfromdata shared/deploy/README.md). make promote: main, once its checks passed;
# make promote status: what main has that production lacks; make rollback SHA=<commit>.
promote:
	$(abspath $(DEPLOY)) promote $(filter status,$(MAKECMDGOALS))

rollback:
	$(abspath $(DEPLOY)) rollback $(SHA)

status:
	@:
