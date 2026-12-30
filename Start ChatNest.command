#!/bin/zsh
set -eu
cd "$(dirname "$0")"
runtime=$(command -v node || true)
if [[ -z "$runtime" || "$("$runtime" -p 'process.versions.node.split(".")[0]')" -lt 22 ]]; then
  runtime=/Applications/ChatGPT.app/Contents/Resources/node
fi
if [[ ! -x "$runtime" ]]; then
  echo '请先安装 Node.js 22 或以上版本。'
  exit 1
fi
address="http://127.0.0.1:${CHATNEST_PORT:-8787}/"
is_running() {
  curl -sf --noproxy '*' --max-time 1 "$address" | grep -q 'meta name="chatnest-harness"'
}
if is_running; then
  open "$address"
  exit 0
fi
"$runtime" harness/server.mjs &
server_pid=$!
trap 'kill "$server_pid" 2>/dev/null || true' EXIT
for i in {1..40}; do
  if is_running; then
    open "$address"
    break
  fi
  sleep .15
done
echo '请保持此窗口开启。按 Control-C 停止模型服务。'
wait "$server_pid"
