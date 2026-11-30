#!/usr/bin/env bash
set -euo pipefail

launcher=$(realpath scripts/avante-nvim)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/project" "$tmp/home/.config/nvim" "$tmp/home/.local/share/nvim/site" \
  "$tmp/home/.local/share/nvim/mason/bin" "$tmp/runtime/bin" "$tmp/tools/bin" "$tmp/home/.local/bin" "$tmp/home/shims"
printf 'installed server\n' > "$tmp/home/.local/share/nvim/mason/bin/server"
cat > "$tmp/tools/bin/example-tool" <<'EOF'
#!/bin/bash
printf 'available\n'
EOF
chmod +x "$tmp/tools/bin/example-tool"
ln -s "$tmp/tools/bin/example-tool" "$tmp/home/shims/example-tool"
ln -s "$tmp/home/shims/example-tool" "$tmp/home/.local/bin/example-tool"
printf 'secret\n' > "$tmp/home/secret"
printf 'outside\n' > "$tmp/outside"
ln -s "$tmp/outside" "$tmp/project/escape"
cat > "$tmp/runtime/bin/nvim" <<'EOF'
#!/bin/bash
set -eu
if [[ ${AVANTE_SANDBOX:-0} != 1 ]]; then
  printf 'unsandboxed\n'
  exit
fi
[[ ${AGENT_BOX:-} == 1 && ${AVANTE_SANDBOX_ACTIVE:-} == 1 ]]
[[ -d $XDG_CONFIG_HOME/nvim && -d $XDG_DATA_HOME/nvim/site ]]
[[ $(cat "$XDG_DATA_HOME/nvim/mason/bin/server") == 'installed server' ]]
[[ $(example-tool) == available ]]
[[ ! -e $OUTSIDE && ! -e $HOST_HOME/secret && ! -e escape ]]
printf 'allowed\n' > project-write
printf 'temporary\n' > "$XDG_STATE_HOME/state"
if (printf 'denied\n' > "$XDG_CONFIG_HOME/nvim/blocked") 2>/dev/null; then exit 1; fi
if (printf 'denied\n' > "$XDG_DATA_HOME/nvim/site/blocked") 2>/dev/null; then exit 1; fi
if (printf 'denied\n' > "$XDG_DATA_HOME/nvim/mason/bin/server") 2>/dev/null; then exit 1; fi
if (printf 'denied\n' > "$TOOL_PREFIX/bin/example-tool") 2>/dev/null; then exit 1; fi
if (printf 'denied\n' > /usr/avante-sandbox-test) 2>/dev/null; then exit 1; fi
printf 'sandboxed\n'
EOF
chmod +x "$tmp/runtime/bin/nvim"
export HOME="$tmp/home" HOST_HOME="$tmp/home" OUTSIDE="$tmp/outside" TOOL_PREFIX="$tmp/tools"
export PATH="$tmp/runtime/bin:$tmp/home/.local/bin:/usr/bin:/bin"
cd "$tmp/project"
[[ $(AVANTE_SANDBOX=0 "$launcher") == unsandboxed ]]
[[ $(AVANTE_SANDBOX=1 "$launcher") == sandboxed ]]
[[ $(cat project-write) == allowed ]]
[[ $(cat "$tmp/outside") == outside ]]
if XDG_CONFIG_HOME="$tmp/missing" AVANTE_SANDBOX=1 "$launcher" >/dev/null 2>&1; then
  echo 'Expected missing Neovim configuration to fail closed' >&2
  exit 1
fi

cd "$tmp"
if AVANTE_SANDBOX=1 "$launcher" >/dev/null 2>&1; then
  echo 'Expected broad project root to be rejected' >&2
  exit 1
fi
