#!/usr/bin/env bash
set -euo pipefail

launcher=$(realpath scripts/avante-nvim)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
mkdir -p "$tmp/project" "$tmp/home/.config/nvim" "$tmp/home/.local/share/nvim/site" \
  "$tmp/home/.local/share/nvim/mason/bin" "$tmp/home/.local/share/nvim/avante/copilot" "$tmp/home/.local/state/nvim/avante" \
  "$tmp/runtime/bin" "$tmp/tools/bin" "$tmp/home/.local/bin" "$tmp/home/shims"
printf 'existing fixture\n' > "$tmp/home/.local/share/nvim/avante/copilot/auth"
printf 'existing chat\n' > "$tmp/home/.local/state/nvim/avante/chat"
printf 'installed server\n' > "$tmp/home/.local/share/nvim/mason/bin/server"
printf 'config\n' > "$tmp/home/.config/nvim/init.lua"
printf '{"plugins":{}}\n' > "$tmp/home/.config/nvim/nvim-pack-lock.json"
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
if [[ ${EXPECT_AUTH:-none} == none ]]; then
  [[ ! -e $XDG_DATA_HOME/nvim/avante/copilot/auth ]]
else
  [[ $(cat "$XDG_DATA_HOME/nvim/avante/copilot/auth") == "$EXPECT_AUTH" ]]
fi
printf '%s\n' "${WRITE_AUTH:-updated fixture}" > "$XDG_DATA_HOME/nvim/avante/copilot/auth"
printf 'allowed\n' > project-write
printf 'temporary\n' > "$XDG_STATE_HOME/state"
if [[ ${EXPECT_CHAT:-none} == none ]]; then
  [[ ! -e $XDG_STATE_HOME/nvim/avante/chat ]]
else
  [[ $(cat "$XDG_STATE_HOME/nvim/avante/chat") == "$EXPECT_CHAT" ]]
fi
printf '%s\n' "${WRITE_CHAT:-sandbox chat}" > "$XDG_STATE_HOME/nvim/avante/chat"
if [[ ${EXPECT_LOCK:-1} == 1 ]]; then
  [[ $(cat "$XDG_CONFIG_HOME/nvim/nvim-pack-lock.json") == '{"plugins":{}}' ]]
else
  [[ ! -e $XDG_CONFIG_HOME/nvim/nvim-pack-lock.json ]]
fi
printf 'temporary lock\n' > "$XDG_CONFIG_HOME/nvim/nvim-pack-lock.json"
if (printf 'denied\n' > "$XDG_CONFIG_HOME/nvim/init.lua") 2>/dev/null; then exit 1; fi
if (printf 'denied\n' > "$XDG_DATA_HOME/nvim/site/blocked") 2>/dev/null; then exit 1; fi
if (printf 'denied\n' > "$XDG_DATA_HOME/nvim/mason/bin/server") 2>/dev/null; then exit 1; fi
if (printf 'denied\n' > "$TOOL_PREFIX/bin/example-tool") 2>/dev/null; then exit 1; fi
if (printf 'denied\n' > /usr/avante-sandbox-test) 2>/dev/null; then exit 1; fi
printf 'sandboxed\n'
EOF
chmod +x "$tmp/runtime/bin/nvim"
export HOME="$tmp/home" HOST_HOME="$tmp/home" OUTSIDE="$tmp/outside" TOOL_PREFIX="$tmp/tools"
unset XDG_DATA_HOME XDG_STATE_HOME
export PATH="$tmp/runtime/bin:$tmp/home/.local/bin:/usr/bin:/bin"
cd "$tmp/project"
[[ $(AVANTE_SANDBOX=0 "$launcher") == unsandboxed ]]
[[ $(EXPECT_AUTH='existing fixture' EXPECT_CHAT='existing chat' AVANTE_SANDBOX=1 "$launcher") == sandboxed ]]
[[ $(cat "$tmp/home/.local/share/nvim/avante/copilot/auth") == 'updated fixture' ]]
[[ $(cat "$tmp/home/.local/state/nvim/avante/chat") == 'sandbox chat' ]]
[[ $(cat project-write) == allowed ]]
[[ $(cat "$tmp/outside") == outside ]]
[[ $(cat "$tmp/home/.config/nvim/nvim-pack-lock.json") == '{"plugins":{}}' ]]
rm "$tmp/home/.config/nvim/nvim-pack-lock.json"
export EXPECT_AUTH='updated fixture'
[[ $(EXPECT_LOCK=0 EXPECT_CHAT='sandbox chat' AVANTE_SANDBOX=1 "$launcher") == sandboxed ]]
[[ $(EXPECT_LOCK=0 XDG_STATE_HOME="$tmp/custom-state" AVANTE_SANDBOX=1 "$launcher") == sandboxed ]]
[[ $(cat "$tmp/custom-state/nvim/avante/chat") == 'sandbox chat' ]]
[[ $(EXPECT_LOCK=0 EXPECT_CHAT='sandbox chat' WRITE_CHAT='updated chat' XDG_STATE_HOME="$tmp/custom-state" AVANTE_SANDBOX=1 "$launcher") == sandboxed ]]
[[ $(cat "$tmp/custom-state/nvim/avante/chat") == 'updated chat' ]]
mkdir -p "$tmp/unsafe-state/nvim"
ln -s "$tmp/home/.config/nvim" "$tmp/unsafe-state/nvim/avante"
if XDG_STATE_HOME="$tmp/unsafe-state" AVANTE_SANDBOX=1 "$launcher" >/dev/null 2>&1; then
  echo 'Expected read-only config directory to be rejected as history storage' >&2
  exit 1
fi
mkdir -p "$tmp/custom-data/nvim/site" "$tmp/custom-data/nvim/mason/bin"
printf 'installed server\n' > "$tmp/custom-data/nvim/mason/bin/server"
[[ $(EXPECT_AUTH=none EXPECT_LOCK=0 EXPECT_CHAT='sandbox chat' XDG_DATA_HOME="$tmp/custom-data" AVANTE_SANDBOX=1 "$launcher") == sandboxed ]]
[[ $(cat "$tmp/custom-data/nvim/avante/copilot/auth") == 'updated fixture' ]]
[[ $(stat -c '%a' "$tmp/custom-data/nvim/avante/copilot") == 700 ]]
mkdir -p "$tmp/unsafe-data/nvim/site" "$tmp/unsafe-data/nvim/avante"
ln -s "$tmp/home/.config/nvim" "$tmp/unsafe-data/nvim/avante/copilot"
if XDG_DATA_HOME="$tmp/unsafe-data" AVANTE_SANDBOX=1 "$launcher" >/dev/null 2>&1; then
  echo 'Expected read-only config directory to be rejected as Copilot storage' >&2
  exit 1
fi

# CUDA's PATH entry can go through a symlink outside /usr, even when its final
# target is within /usr. Reproduce this without modifying the host filesystem.
mkdir -p "$tmp/cuda"
cat > "$tmp/cuda/nvcc" <<'EOF'
#!/bin/bash
printf 'cuda-available\n'
EOF
chmod +x "$tmp/cuda/nvcc"
mkdir -p "$tmp/fakebin"
cat > "$tmp/fakebin/bwrap" <<'EOF'
#!/bin/bash
printf '%s\0' "$@" > "$BWRAP_ARGS"
EOF
chmod +x "$tmp/fakebin/bwrap"
bwrap --ro-bind / / --dev /dev --proc /proc --bind "$tmp" "$tmp" --tmpfs /usr/local --tmpfs /opt \
  --dir /usr/local/cuda-12.8/bin --ro-bind "$tmp/cuda/nvcc" /usr/local/cuda-12.8/bin/nvcc \
  --symlink /opt/cuda /usr/local/cuda --symlink /usr/local/cuda-12.8 /opt/cuda \
  --dir /opt/external/bin --ro-bind "$tmp/cuda/nvcc" /opt/external/bin/nvcc \
  --symlink /opt/external /usr/local/cuda-external \
  --setenv AVANTE_SANDBOX 1 --setenv BWRAP_ARGS "$tmp/bwrap-args" \
  --setenv PATH "$tmp/fakebin:$PATH:/usr/local/cuda/bin:/usr/local/cuda-external/bin" \
  -- /bin/bash -c 'cd "$1" && exec "$2"' -- "$tmp/project" "$launcher"
mapfile -d '' -t sandbox_args < "$tmp/bwrap-args"
for ((i = 0; i < ${#sandbox_args[@]}; i++)); do
  if [[ ${sandbox_args[i]} == --ro-bind && ( ${sandbox_args[i+2]} == /usr/local/cuda/bin || ${sandbox_args[i+2]} == /usr/local/cuda-external/bin ) ]]; then
    echo 'Unexpected bind through CUDA symlink in read-only /usr' >&2
    exit 1
  fi
  if [[ ${sandbox_args[i]} == --ro-bind && ${sandbox_args[i+1]} == /opt/external/bin && ${sandbox_args[i+2]} == /opt/external/bin ]]; then
    found_external=1
  fi
  if [[ ${sandbox_args[i]} == --setenv && ${sandbox_args[i+1]} == PATH ]]; then
    [[ :${sandbox_args[i+2]}: == *:/usr/local/cuda-12.8/bin:* ]]
    [[ :${sandbox_args[i+2]}: == *:/opt/external/bin:* ]]
    found_path=1
  fi
done
[[ ${found_path:-0} == 1 ]]
[[ ${found_external:-0} == 1 ]]

# Rocky Linux stores certificate bundles beneath /etc/pki, with /etc/ssl
# commonly linking to it. Verify the launcher exposes both read-only.
bwrap --ro-bind / / --dev /dev --proc /proc --bind "$tmp" "$tmp" --tmpfs /etc \
  --dir /etc/pki/tls/certs --symlink pki/tls /etc/ssl \
  --setenv AVANTE_SANDBOX 1 --setenv BWRAP_ARGS "$tmp/bwrap-args" \
  --setenv PATH "$tmp/fakebin:$PATH" \
  -- /bin/bash -c 'cd "$1" && exec "$2"' -- "$tmp/project" "$launcher"
mapfile -d '' -t sandbox_args < "$tmp/bwrap-args"
found_pki=0
for ((i = 0; i + 2 < ${#sandbox_args[@]}; i++)); do
  if [[ ${sandbox_args[i]} == --ro-bind && ${sandbox_args[i+1]} == /etc/pki && ${sandbox_args[i+2]} == /etc/pki ]]; then
    found_pki=1
  fi
done
[[ $found_pki == 1 ]]

# The cluster module tree and system modulefile directories must be mounted
# read-only, and the module tree cannot become a writable project root.
bwrap --ro-bind /usr /usr --ro-bind /bin /bin --ro-bind /lib /lib --ro-bind /lib64 /lib64 \
  --dev /dev --proc /proc --bind "$tmp" "$tmp" --ro-bind "$launcher" "$launcher" \
  --dir /etc/scl/modulefiles --dir /etc/modulefiles \
  --dir /tachyon/groups/gbioinfo/Appz/modules \
  --dir /tachyon/groups/gbioinfo/Appz/easybuild/modules/all \
  --symlink /tachyon/groups/gbioinfo/Appz /tachyon/alias \
  --setenv AVANTE_SANDBOX 1 --setenv BWRAP_ARGS "$tmp/bwrap-args" \
  --setenv PATH "$tmp/fakebin:$PATH" \
  -- /bin/bash -c '
    cd "$1"
    if ! "$2" 2>"$3"; then cat "$3" >&2; exit 1; fi
    cd /tachyon/alias/modules
    if "$2" >/dev/null 2>&1; then
      echo "Expected shared module tree to be rejected as project" >&2
      exit 1
    fi
  ' -- "$tmp/project" "$launcher" "$tmp/module-test-stderr"
mapfile -d '' -t sandbox_args < "$tmp/bwrap-args"
for path in /etc/scl/modulefiles /etc/modulefiles /tachyon/groups/gbioinfo/Appz; do
  found=0
  for ((i = 0; i + 2 < ${#sandbox_args[@]}; i++)); do
    if [[ ${sandbox_args[i]} == --ro-bind && ${sandbox_args[i+1]} == "$path" && ${sandbox_args[i+2]} == "$path" ]]; then
      found=1
    fi
  done
  [[ $found == 1 ]] || { echo "Missing read-only module mount: $path" >&2; exit 1; }
done

if XDG_CONFIG_HOME="$tmp/missing" AVANTE_SANDBOX=1 "$launcher" >/dev/null 2>&1; then
  echo 'Expected missing Neovim configuration to fail closed' >&2
  exit 1
fi

cd "$tmp"
if AVANTE_SANDBOX=1 "$launcher" >/dev/null 2>&1; then
  echo 'Expected broad project root to be rejected' >&2
  exit 1
fi
