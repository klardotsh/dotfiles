.POSIX:

CHEZMOI ?= chezmoi
SOURCE_DIR = $$(pwd)
ROOT_SOURCE_DIR = $$(pwd)/root/etc
ROOT_CONFIG = $$(pwd)/root/.chezmoi.root.toml
THEMES_DIR = $(HOME)/.cache/ghostty-themes
THEMES_REPO = https://github.com/mbadolato/iTerm2-Color-Schemes.git

.PHONY: bootstrap user-init user-status user-diff user-dry-run user-apply \
	user-add user-postapply systemd-user system-status system-diff system-dry-run \
	system-apply system-add themes-sync lint

LINT_SCRIPT = home/bin/executable_tmux.sh
# ASCII 35 is '#'. A literal '#' in a make variable starts a comment.
SHELL_SCRIPTS = $(shell git ls-files -z | xargs -0 awk 'FNR == 1 && substr($$0, 1, 2) == sprintf("%c!", 35) && /(\/(sh|bash|dash|ksh)|env[ ]+(sh|bash|dash|ksh))( |$$)/ { print FILENAME }')

# Older shell scripts have pre-existing warning-level findings. Gate every
# shell script on errors, and check the maintained script at full severity.
lint:
	@command -v shellcheck >/dev/null 2>&1 || { printf '%s\n' 'shellcheck is not installed' >&2; exit 1; }
	@shellcheck -x -S error $(SHELL_SCRIPTS)
	@shellcheck -x $(LINT_SCRIPT)

bootstrap: user-init
	@$(MAKE) systemd-user
	@$(MAKE) user-postapply
	@$(MAKE) system-apply

user-init:
	$(CHEZMOI) --source "$(SOURCE_DIR)" init --guess-repo-url=false

user-status:
	$(CHEZMOI) --source "$(SOURCE_DIR)" status

user-diff:
	$(CHEZMOI) --source "$(SOURCE_DIR)" diff

# A verbose apply starts the diff pager and can prompt for a drifted target at
# the same time. The pager and the prompt then fight for the terminal input.
# Disable the pager for the preview. See
# https://github.com/twpayne/chezmoi/issues/4874
user-dry-run:
	$(CHEZMOI) --source "$(SOURCE_DIR)" apply --dry-run --verbose --no-pager

themes-sync:
	@if test -d "$(THEMES_DIR)/.git"; then \
		if git -C "$(THEMES_DIR)" fetch --quiet --depth 1 --no-tags origin 2>/dev/null; then \
			git -C "$(THEMES_DIR)" reset --hard FETCH_HEAD >/dev/null; \
		else \
			printf 'warning: could not update %s; using cached themes\n' "$(THEMES_DIR)" >&2; \
		fi; \
	else \
		git clone --quiet --depth 1 --filter=blob:none --sparse "$(THEMES_REPO)" "$(THEMES_DIR)" || { \
			printf '%s\n' 'error: no cached theme checkout and clone failed' >&2; \
			exit 1; \
		}; \
		git -C "$(THEMES_DIR)" sparse-checkout set ghostty >/dev/null; \
	fi

user-apply: themes-sync user-dry-run
	@printf 'Apply user changes? [y/N] '; read -r answer; \
	case "$$answer" in [yY]|[yY][eE][sS]) ;; *) printf '%s\n' 'Aborted.' >&2; exit 1 ;; esac
	$(CHEZMOI) --source "$(SOURCE_DIR)" apply

user-add:
	@test -n "$(TARGET)" || { printf '%s\n' 'Set TARGET to a user target.' >&2; exit 2; }
	$(CHEZMOI) --source "$(SOURCE_DIR)" add "$(TARGET)"

user-postapply: user-apply
	@command -v curl >/dev/null 2>&1
	@command -v fish >/dev/null 2>&1
	@command -v git >/dev/null 2>&1
	@mkdir -p "$(HOME)/.tmux/plugins"
	@test -d "$(HOME)/.tmux/plugins/tpm" || git clone https://github.com/tmux-plugins/tpm "$(HOME)/.tmux/plugins/tpm"
	url=$$(awk '!/^#/ && NF { print; exit }' "$(SOURCE_DIR)/wallpaper.txt") && \
	test -n "$$url" && \
	curl -L -o "$(HOME)/.wallpaper" "$$url"
	if test "`uname -s`" = Darwin; then \
		curl -L -o "$(HOME)/bin/git-prompt.sh" https://raw.githubusercontent.com/git/git/master/contrib/completion/git-prompt.sh; \
	fi
	nvim --headless +JetpackSync +qall
	@printf '%s\n' 'Disregard any "not synchronized" error from JetpackSync above.' >&2
	nvim --headless +TSUpdate +qall

systemd-user:
	$(CHEZMOI) --source "$(SOURCE_DIR)" apply \
		"$(HOME)/.config/systemd/user/noirpass.service" \
		"$(HOME)/.config/systemd/user/noirpass.service.d/10-store-check.conf" \
		"$(HOME)/.local/share/dbus-1/services/org.freedesktop.secrets.service"
	@if command -v systemctl >/dev/null 2>&1 && systemctl --user show-environment >/dev/null 2>&1; then \
		systemctl --user daemon-reload; \
		systemctl --user disable noirpass.service 2>/dev/null || true; \
		if systemctl --user cat gpg-agent.socket >/dev/null 2>&1; then \
			systemctl --user enable --now gpg-agent.socket; \
		fi; \
	fi
	@if command -v dbus-send >/dev/null 2>&1; then \
		dbus-send --session --type=method_call --dest=org.freedesktop.DBus / org.freedesktop.DBus.ReloadConfig >/dev/null 2>&1 || true; \
	fi

system-status:
	@if command -v doas >/dev/null 2>&1; then \
		doas $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" status; \
	elif command -v sudo >/dev/null 2>&1; then \
		sudo -E $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" status; \
	else \
		printf '%s\n' 'system-status: neither doas nor sudo is available' >&2; exit 127; \
	fi

system-diff:
	@if command -v doas >/dev/null 2>&1; then \
		doas $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" diff; \
	elif command -v sudo >/dev/null 2>&1; then \
		sudo -E $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" diff; \
	else \
		printf '%s\n' 'system-diff: neither doas nor sudo is available' >&2; exit 127; \
	fi

system-dry-run:
	@if command -v doas >/dev/null 2>&1; then \
		doas $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" apply --dry-run --verbose --no-pager; \
	elif command -v sudo >/dev/null 2>&1; then \
		sudo -E $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" apply --dry-run --verbose --no-pager; \
	else \
		printf '%s\n' 'system-dry-run: neither doas nor sudo is available' >&2; exit 127; \
	fi

system-apply: system-dry-run
	@printf 'Apply system changes? [y/N] '; read -r answer; \
	case "$$answer" in [yY]|[yY][eE][sS]) ;; *) printf '%s\n' 'Aborted.' >&2; exit 1 ;; esac
	@if command -v doas >/dev/null 2>&1; then \
		doas $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" apply; \
	elif command -v sudo >/dev/null 2>&1; then \
		sudo -E $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" apply; \
	else \
		printf '%s\n' 'system-apply: neither doas nor sudo is available' >&2; exit 127; \
	fi

system-add:
	@test -n "$(TARGET)" || { printf '%s\n' 'Set TARGET to a system target.' >&2; exit 2; }
	@if command -v doas >/dev/null 2>&1; then \
		doas $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" add "$(TARGET)"; \
	elif command -v sudo >/dev/null 2>&1; then \
		sudo -E $(CHEZMOI) --source "$(ROOT_SOURCE_DIR)" --destination /etc --config "$(ROOT_CONFIG)" add "$(TARGET)"; \
	else \
		printf '%s\n' 'system-add: neither doas nor sudo is available' >&2; exit 127; \
	fi
