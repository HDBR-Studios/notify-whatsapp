#!/usr/bin/env bash
# Executa o bloco real da action com curl substituído: nenhuma chamada de rede.
set -euo pipefail
raiz=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT

python3 -I - "$raiz/action.yml" > "$tmp/action.sh" <<'PY'
import sys
import yaml

with open(sys.argv[1], encoding="utf-8") as arquivo:
    passo = yaml.safe_load(arquivo)["runs"]["steps"][0]
    assert not any("head_commit" in valor or "runner." in valor for valor in passo["env"].values())
    print(passo["run"])
PY

cat > "$tmp/curl" <<'STUB'
#!/usr/bin/env bash
set -eu
saida=/dev/stdout
formato=''
payload=''
url=''
token=''
while (($#)); do
  case "$1" in
    -q|-s|-S|-sS) ;;
    -o) saida="$2"; shift ;;
    -w) formato="$2"; shift ;;
    -X) [[ "$2" == POST ]] || exit 91; shift ;;
    -H) if [[ "$2" == token:* ]]; then token="$2"; fi; shift ;;
    -d) payload="$2"; shift ;;
    https://*) url="$1" ;;
    *) exit 92 ;;
  esac
  shift
done
[[ "$url" == 'https://provider.invalid/send/text' && "$token" == "token: $UAZAPI_TOKEN" ]] || exit 93
jq -e --arg grupo "$GROUP_JID" \
  '.number == $grupo and (.text | contains("synthetic-content") and contains("synthetic-author")) and (.linkPreview == false)' \
  <<< "$payload" > /dev/null || exit 94
printf 'enviado\n' > "$CHAMADA"

if [[ "$CURL_EXIT" == 0 ]]; then
  printf '%s\n' '{"sender":"synthetic-sender","message":"synthetic-response"}' > "$saida"
else
  printf 'Erro bruto sobre https://provider.invalid/send/text\n' >&2
fi
[[ "$formato" != '%{http_code}' ]] || printf '%s' "$HTTP_CODE"
exit "$CURL_EXIT"
STUB
chmod +x "$tmp/curl"
printf '%s\n' '{"head_commit":{"author":{"name":"synthetic-author"},"message":"synthetic-content\nsynthetic-second-line"}}' > "$tmp/event.json"

provar() {
  local fase="$1" http="$2" curl_exit="$3" diagnostico="$4" log
  : > "$tmp/chamada"
  log=$(env -i PATH="$tmp:/usr/bin:/bin" HOME="$tmp" RUNNER_TEMP="${5:-$tmp}" \
    STATUS="$fase" HTTP_CODE="$http" CURL_EXIT="$curl_exit" CHAMADA="$tmp/chamada" \
    UAZAPI_BASE_URL=https://provider.invalid UAZAPI_TOKEN=synthetic-token GROUP_JID=synthetic-group \
    EVENT_NAME=workflow_dispatch GITHUB_EVENT_PATH="$tmp/event.json" \
    RUNNER_ENVIRONMENT=github-hosted RUNNER_NAME=synthetic-runner RUN_ID=1 RUN_ATTEMPT=1 \
    bash --noprofile --norc -eo pipefail "$tmp/action.sh" 2>&1)
  if [[ ! -s "$tmp/chamada" || "$log" != "[notify-whatsapp] status=$fase $diagnostico" ]]; then
    printf 'Falha: envio ou diagnóstico inesperado em %s (%s/%s).\n' "$fase" "$http" "$curl_exit" >&2
    return 1
  fi
}

for fase in start success failure; do
  provar "$fase" 200 0 'http=200'
  provar "$fase" 503 0 'http=503'
  provar "$fase" 000 6 'curl_exit=6'
done
provar start 200 0 'http=200' "$tmp/sem-diretorio"
printf '10 cenários: saída sanitizada, payload preservado e falhas não bloqueantes.\n'
