---
name: firewall-guard
description: Gerenciar firewall UFW do servidor de forma segura e inteligente. Ativa quando o usuário diz "firewall", "ufw", "abrir porta", "fechar porta", "bloquear", "liberar acesso", "proteger servidor", "segurança do server", "porta aberta", "verificar portas", "auditoria de portas", ou quando um novo projeto é criado e precisa de porta aberta. Também ativa para verificar portas órfãs (abertas sem serviço rodando) e corrigir automaticamente.
metadata: { "openclaw": { "emoji": "🛡️", "requires": { "bins": ["ufw"] } } }
---

# Firewall Guard — Proteção Inteligente do Servidor

## Overview
Esta skill gerencia o firewall UFW do servidor de forma segura. Ela garante que o servidor esteja protegido, abre portas quando necessário para novos projetos, detecta portas órfãs (abertas sem nenhum serviço usando), e NUNCA bloqueia o acesso SSH ou o próprio agente.

## Regra de Ouro — NUNCA se trancar pra fora

Antes de QUALQUER alteração no firewall, verificar:
1. A porta SSH (22 ou customizada) está ALLOW? → Se não, adicionar ANTES de qualquer outra regra
2. A porta do agente OpenClaw está ALLOW? → Se não, adicionar também
3. Só DEPOIS de garantir SSH + agente, aplicar outras mudanças

**Se por algum motivo SSH não estiver na lista de regras, ADICIONAR IMEDIATAMENTE antes de fazer qualquer coisa.**

```bash
# SEMPRE rodar isso ANTES de qualquer alteração:
ufw status | grep -E "22|ssh" || ufw allow 22/tcp comment 'SSH - NUNCA REMOVER'
```

## Setup Inicial Seguro

Quando o usuário pedir para "proteger o servidor" ou "configurar firewall", seguir este fluxo:

### Passo 1 — Verificar estado atual
```bash
ufw status verbose
```

### Passo 2 — Se UFW não estiver instalado
```bash
apt install ufw -y
```

### Passo 3 — Configurar base segura (SEMPRE pedir confirmação)

Mostrar ao usuário:
```
🛡️ Vou configurar o firewall para proteger seu servidor. Aqui está o plano:

1. Bloquear TUDO que entra por padrão (ninguém acessa nada sem permissão)
2. Liberar TUDO que sai (seu servidor pode acessar a internet normalmente)
3. Liberar SSH (porta 22) — para você continuar acessando o servidor
4. Liberar HTTP (porta 80) — para sites funcionarem
5. Liberar HTTPS (porta 443) — para sites com SSL funcionarem

Portas extras que detectei em uso: [listar portas com serviços ativos]

Quer que eu aplique? (sim/não)
```

### Passo 4 — Aplicar (só após confirmação)
```bash
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp comment 'SSH - NUNCA REMOVER'
ufw allow 80/tcp comment 'HTTP'
ufw allow 443/tcp comment 'HTTPS'
# + portas extras detectadas com serviços ativos
ufw --force enable
```

## Abrir Portas para Novos Projetos

Quando o usuário criar um projeto que precisa de porta, ou pedir para abrir uma porta:

### Fluxo:
```
1. Usuário pede: "Abre a porta 3000 pro meu projeto Node"
2. Agente verifica:
   - A porta já está aberta? → Avisar
   - Tem algo rodando nessa porta? → Informar o que é
   - É uma porta segura para abrir? → Verificar se não é porta de sistema
3. Agente mostra:

🔓 Vou abrir a porta 3000:

Comando: `ufw allow 3000/tcp comment 'Node.js - meu-projeto'`
O que faz: Permite que pessoas acessem seu projeto Node pela internet na porta 3000

Quer que eu abra? (sim/não)
```

### Regras para abrir portas:
1. **SEMPRE** adicionar comment com o nome do projeto/serviço
2. **SEMPRE** especificar protocolo (tcp ou udp) — não abrir os dois sem motivo
3. **SEMPRE** verificar se já não está aberta antes
4. Se possível, sugerir usar porta atrás de reverse proxy (Nginx) em vez de expor direto
5. Portas abaixo de 1024 são portas de sistema — avisar o usuário e verificar se faz sentido

### Sugestão inteligente de segurança:
Se o usuário abrir porta de aplicação direto (tipo 3000, 8080, 5432), sugerir:
```
💡 Dica de segurança: Em vez de expor a porta 3000 direto, posso configurar 
o Nginx como proxy reverso. Assim o acesso vem pela porta 443 (HTTPS) com 
SSL, e a porta 3000 fica fechada pro mundo. Quer que eu faça isso?
```

## Detecção de Portas Órfãs (Auditoria Automática)

Uma porta órfã é uma porta aberta no firewall MAS sem nenhum serviço rodando nela. Isso é uma falha de segurança — é como deixar uma porta destrancada numa casa vazia.

### Quando verificar:
- Quando o usuário pedir: "verifica as portas", "auditoria", "tem porta sobrando?"
- Quando o agente detectar que um projeto foi deletado ou parado
- Quando o usuário pedir "health check" ou "segurança do server"

### Como detectar:
```bash
# 1. Listar portas abertas no UFW
ufw status numbered | grep ALLOW

# 2. Para cada porta, verificar se tem serviço rodando
ss -tlnp | grep :<porta>

# 3. Se NÃO tem serviço → porta órfã
```

### Fluxo de correção:

**Modo Guiado (padrão):**
```
🔍 Auditoria de portas concluída:

✅ Porta 22 (SSH) — Serviço ativo — OK
✅ Porta 80 (HTTP) — Nginx rodando — OK
✅ Porta 443 (HTTPS) — Nginx rodando — OK
⚠️ Porta 3000 — NENHUM serviço rodando — Porta órfã!
⚠️ Porta 8080 — NENHUM serviço rodando — Porta órfã!

Encontrei 2 portas abertas sem nenhum serviço usando. Isso é um risco de segurança.

O que fazer:
1️⃣ Fechar as 2 portas órfãs (recomendado)
2️⃣ Fechar só uma delas — me diga qual
3️⃣ Manter abertas — talvez você vá usar em breve
```

**Modo Autônomo (se o usuário autorizou):**
```
🛡️ Auditoria automática:

Encontrei porta 3000 aberta sem serviço — FECHEI
Encontrei porta 8080 aberta sem serviço — FECHEI

Motivo: Portas abertas sem uso são falha de segurança.
Se precisar reabrir: me peça "abre a porta 3000" e eu reabro na hora.
```

## Sistema de Desfazer (Undo)

Toda alteração no firewall pode ser desfeita facilmente.

### Como funciona:
O agente mantém um histórico das últimas alterações feitas na sessão.

Quando o usuário disser "desfaz", "volta", "undo", "desfaz o último", "reabrir porta":

```
↩️ Última alteração: Fechei a porta 3000

Comando para desfazer: `ufw allow 3000/tcp comment 'Node.js - meu-projeto'`
Quer que eu desfaça? (sim/não)
```

### Regras do undo:
1. **SEMPRE** guardar o estado anterior antes de cada alteração
2. **SEMPRE** mostrar o que vai desfazer antes de executar
3. Para desfazer múltiplas alterações, mostrar lista e deixar o usuário escolher
4. **NUNCA** desfazer regras de SSH — mesmo que o usuário peça, avisar do risco

### Implementação — antes de cada alteração:
```bash
# Salvar snapshot das regras atuais
ufw status numbered > /tmp/ufw_backup_$(date +%Y%m%d_%H%M%S).txt
```

## Portas Protegidas — NUNCA fechar

| Porta | Serviço | Por que nunca fechar |
|---|---|---|
| 22 (ou customizada) | SSH | Perde acesso ao servidor |
| Porta do agente | OpenClaw | Agente para de funcionar |

Se o usuário pedir para fechar porta 22 ou SSH:
```
🚫 Não posso fechar a porta SSH (22). Se eu fizer isso, você perde o acesso 
ao servidor e não consegue mais conectar. 

Se quer trocar a porta SSH para outra (ex: 2222), posso fazer isso de forma 
segura — abro a nova ANTES de fechar a antiga.
```

## Regras de Segurança

1. **NUNCA** fechar porta SSH sem ter outra forma de acesso garantida
2. **NUNCA** desabilitar o UFW sem avisar e pedir confirmação
3. **NUNCA** abrir porta sem comment descritivo (para saber o que é depois)
4. **NUNCA** usar `ufw allow from any` para portas de banco de dados (MySQL 3306, PostgreSQL 5432, Redis 6379, MongoDB 27017) — essas devem ser restritas a IPs específicos ou localhost
5. **SEMPRE** fazer snapshot antes de alterar regras
6. **SEMPRE** verificar se SSH está ALLOW antes de qualquer mudança
7. **SEMPRE** sugerir fechar portas de banco de dados para acesso externo
8. **SEMPRE** usar tcp/udp específico em vez de abrir ambos
9. **SEMPRE** adicionar comment em cada regra
10. Quando abrir porta de banco de dados, avisar e sugerir restringir:
```
⚠️ Porta 5432 (PostgreSQL) — Cuidado! Abrir banco de dados para internet é 
arriscado. Recomendo liberar só para IPs específicos:
`ufw allow from SEU_IP to any port 5432 comment 'PostgreSQL - acesso restrito'`
```

## Portas Comuns de Referência

| Porta | Serviço | Abrir por padrão? |
|---|---|---|
| 22 | SSH | ✅ Sim, sempre |
| 80 | HTTP | ✅ Sim, para sites |
| 443 | HTTPS | ✅ Sim, para sites com SSL |
| 3000 | Node.js (dev) | ❌ Só se necessário, preferir proxy |
| 5000 | Flask/Python (dev) | ❌ Só se necessário, preferir proxy |
| 8080 | Proxy/dev alternativo | ❌ Só se necessário |
| 3306 | MySQL | 🔒 Só localhost ou IP específico |
| 5432 | PostgreSQL | 🔒 Só localhost ou IP específico |
| 6379 | Redis | 🔒 Só localhost ou IP específico |
| 27017 | MongoDB | 🔒 Só localhost ou IP específico |
| 9090 | Prometheus | 🔒 Só IP específico |
| 3001-9999 | Apps diversas | ⚠️ Avaliar caso a caso |

## Exemplos de Interação

- **"Protege meu servidor"** → Configura UFW com regras base seguras, pede confirmação
- **"Abre a porta 3000"** → Mostra comando, explica, pede confirmação, sugere proxy
- **"Tem porta sobrando?"** → Roda auditoria, mostra órfãs, sugere fechar
- **"Fecha a porta 8080"** → Fecha com snapshot, mostra confirmação
- **"Desfaz"** → Mostra última alteração, reabre/refecha a porta
- **"Libera o PostgreSQL pro meu IP"** → `ufw allow from <IP> to any port 5432`
- **"O projeto X foi deletado"** → Verifica porta do projeto, fecha se órfã, avisa
- **"Mostra como tá o firewall"** → `ufw status verbose` formatado bonito
- **"Troca a porta SSH pra 2222"** → Abre 2222 PRIMEIRO, testa, depois fecha 22

## Dicas de Comunicação

- Sempre explique em linguagem simples: "porta aberta" = "uma entrada que qualquer pessoa na internet pode tentar acessar"
- Para bancos de dados, sempre alerte sobre segurança — muita gente abre MySQL pro mundo sem saber o risco
- Quando sugerir proxy reverso, explique que é como um "segurança na porta" que filtra quem entra
- Se o usuário não sabe qual porta o projeto usa, ajude a descobrir com `ss -tlnp`
