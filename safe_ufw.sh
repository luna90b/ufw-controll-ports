#!/usr/bin/env bash
# firewall-guard: Safe UFW Wrapper
# Executa comandos UFW com snapshot automático e proteção SSH
# Uso: ./safe_ufw.sh "<comando_ufw>" 
# Exemplos:
#   ./safe_ufw.sh "allow 3000/tcp comment 'Node app'"
#   ./safe_ufw.sh "deny 8080"
#   ./safe_ufw.sh "undo"          → desfaz última alteração
#   ./safe_ufw.sh "history"       → mostra histórico

set -euo pipefail

CMD="${1:-}"
SNAPSHOT_DIR="${HOME}/.openclaw/skills/firewall-guard/snapshots"
HISTORY_FILE="${HOME}/.openclaw/skills/firewall-guard/history.log"

mkdir -p "$SNAPSHOT_DIR"
touch "$HISTORY_FILE"

# ===== FUNÇÕES =====

check_ssh_safe() {
    # Verifica se SSH ainda está permitido
    if ! ufw status 2>/dev/null | grep -qE "22/(tcp|udp).*ALLOW|22.*ALLOW"; then
        echo "🚨 ALERTA: SSH (porta 22) não está nas regras! Adicionando imediatamente..."
        ufw allow 22/tcp comment 'SSH - EMERGENCIA - restaurado automaticamente'
        echo "[$(date)] EMERGENCY: SSH re-added" >> "$HISTORY_FILE"
    fi
}

save_snapshot() {
    local TIMESTAMP=$(date +%Y%m%d_%H%M%S)
    ufw status numbered > "$SNAPSHOT_DIR/snapshot_${TIMESTAMP}.txt" 2>/dev/null
    echo "$TIMESTAMP"
}

# ===== COMANDOS ESPECIAIS =====

if [[ -z "$CMD" ]]; then
    echo '{"success": false, "error": "Nenhum comando fornecido"}'
    exit 1
fi

# Histórico
if [[ "$CMD" == "history" ]]; then
    echo "📋 Últimas 20 alterações:"
    tail -20 "$HISTORY_FILE"
    exit 0
fi

# Undo
if [[ "$CMD" == "undo" ]]; then
    LATEST=$(ls -t "$SNAPSHOT_DIR"/snapshot_*.txt 2>/dev/null | head -1)
    if [[ -z "$LATEST" ]]; then
        echo '{"success": false, "error": "Nenhum snapshot encontrado para restaurar"}'
        exit 1
    fi
    echo "📸 Restaurando snapshot: $(basename "$LATEST")"
    echo "Estado que será restaurado:"
    cat "$LATEST"
    echo ""
    echo '{"success": true, "snapshot": "'"$(basename "$LATEST")"'", "action": "Mostrar ao usuário e pedir confirmação antes de aplicar"}'
    exit 0
fi

# ===== PROTEÇÃO: BLOQUEAR COMANDOS PERIGOSOS =====

CMD_LOWER=$(echo "$CMD" | tr '[:upper:]' '[:lower:]')

# Nunca fechar SSH
if echo "$CMD_LOWER" | grep -qE "(delete|deny|reject|remove).*22" || echo "$CMD_LOWER" | grep -qE "(delete|deny|reject|remove).*ssh"; then
    echo '{"success": false, "error": "🚫 BLOQUEADO: Não posso fechar a porta SSH (22). Isso trancaria você pra fora do servidor.", "blocked": true}'
    exit 1
fi

# Nunca desabilitar UFW sem aviso
if echo "$CMD_LOWER" | grep -qE "^disable$"; then
    echo '{"success": false, "error": "⚠️ Desabilitar o firewall deixa TODAS as portas abertas. Use com extrema cautela.", "needs_confirmation": true}'
    exit 1
fi

# Nunca reset sem aviso
if echo "$CMD_LOWER" | grep -qE "^reset$"; then
    echo '{"success": false, "error": "⚠️ Reset remove TODAS as regras do firewall, incluindo SSH.", "needs_confirmation": true}'
    exit 1
fi

# ===== AVISO PARA PORTAS DE BANCO DE DADOS =====

if echo "$CMD_LOWER" | grep -qE "allow.*(3306|5432|6379|27017)"; then
    if ! echo "$CMD_LOWER" | grep -qE "from "; then
        echo '{"success": false, "warning": "⚠️ Você está abrindo uma porta de banco de dados para TODA a internet. Recomendo restringir a um IP específico: ufw allow from SEU_IP to any port PORTA", "needs_confirmation": true}'
        exit 1
    fi
fi

# ===== EXECUTAR COMANDO =====

# Garantir SSH antes de tudo
check_ssh_safe

# Snapshot antes da alteração
SNAP_ID=$(save_snapshot)

# Executar
OUTPUT=$(ufw $CMD 2>&1) || EXIT_CODE=$?
EXIT_CODE=${EXIT_CODE:-0}

# Log
echo "[$(date)] CMD: ufw $CMD | EXIT: $EXIT_CODE | SNAP: $SNAP_ID" >> "$HISTORY_FILE"

# Verificar SSH depois da alteração (paranoia saudável)
check_ssh_safe

if [[ $EXIT_CODE -eq 0 ]]; then
    echo "$OUTPUT"
    echo ""
    echo '{"success": true, "command": "ufw '"$CMD"'", "snapshot": "'"$SNAP_ID"'", "output": "'"$(echo "$OUTPUT" | head -3)"'"}'
else
    echo '{"success": false, "command": "ufw '"$CMD"'", "error": "'"$(echo "$OUTPUT" | head -3)"'", "exit_code": '$EXIT_CODE'}'
fi

exit $EXIT_CODE
