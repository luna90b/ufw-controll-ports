#!/usr/bin/env bash
# firewall-guard: Port Auditor
# Detecta portas abertas no UFW sem serviço rodando (portas órfãs)
# Uso: ./port_audit.sh
# Output: JSON com status de cada porta

set -euo pipefail

# Portas que NUNCA devem ser fechadas
PROTECTED_PORTS=("22" "ssh")

# Verificar se UFW está ativo
UFW_STATUS=$(ufw status 2>/dev/null | head -1)
if echo "$UFW_STATUS" | grep -qi "inactive"; then
    echo '{"status": "ufw_inactive", "message": "UFW está desativado", "ports": []}'
    exit 0
fi

echo '{"status": "ok", "ports": ['

FIRST=true

# Pegar portas abertas do UFW (só ALLOW)
ufw status | grep "ALLOW" | while read -r line; do
    # Extrair porta
    PORT=$(echo "$line" | awk '{print $1}' | grep -oE '^[0-9]+' || continue)
    
    if [[ -z "$PORT" ]]; then
        continue
    fi
    
    # Verificar se é porta protegida
    IS_PROTECTED=false
    for pp in "${PROTECTED_PORTS[@]}"; do
        if [[ "$PORT" == "$pp" ]]; then
            IS_PROTECTED=true
            break
        fi
    done
    
    # Verificar se tem serviço rodando na porta
    SERVICE_INFO=$(ss -tlnp 2>/dev/null | grep ":${PORT} " | head -1)
    HAS_SERVICE=false
    PROCESS_NAME="none"
    
    if [[ -n "$SERVICE_INFO" ]]; then
        HAS_SERVICE=true
        PROCESS_NAME=$(echo "$SERVICE_INFO" | grep -oP 'users:\(\("\K[^"]+' || echo "unknown")
    fi
    
    # Extrair comment do UFW (se existir)
    COMMENT=$(echo "$line" | grep -oP '#\s*\K.*' || echo "")
    
    # Determinar status
    STATUS="active"
    if [[ "$HAS_SERVICE" == false && "$IS_PROTECTED" == false ]]; then
        STATUS="orphan"
    elif [[ "$IS_PROTECTED" == true ]]; then
        STATUS="protected"
    fi
    
    # Output
    if [[ "$FIRST" == true ]]; then
        FIRST=false
    else
        echo ","
    fi
    
    echo "  {\"port\": $PORT, \"status\": \"$STATUS\", \"has_service\": $HAS_SERVICE, \"process\": \"$PROCESS_NAME\", \"protected\": $IS_PROTECTED, \"comment\": \"$COMMENT\"}"

done

echo ""
echo "]}"
