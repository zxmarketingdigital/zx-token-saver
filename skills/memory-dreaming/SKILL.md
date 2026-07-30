---
name: memory-dreaming
description: "Auditoria e consolidação periódica da memória Claude. Use quando MEMORY.md > 150 linhas, qualquer arquivo > 10KB, Claude esquecendo coisas, ou a cada 2-3 semanas. Também pode ser invocado manualmente: /memory-dreaming"
model: sonnet
effort: high
---

# /memory-dreaming

- Diagnostico: orfaos, duplicatas, dados errados, arquivos monstro >10KB.
- Correcoes rapidas: indexar, dedup, corrigir paths/numeros/tokens.
- Dividir arquivos monstro em `feedback_{tema}.md` / `project_{tema}.md`.
- Salience audit (decay-aware): aplicar decay `−0.02/semana` desde `last_confirmed`, arquivar `confidence < 0.4` em `_archive/` (nunca deletar). `reference`/`user`/`permanent:true` isentos.
- Validar: MEMORY.md <150 linhas, zero `[PREENCHER]`, sem orfaos.
- Manter aqui a lista de "fatos canonicos" que costumam se propagar errados na memoria
  (telefone, email, nome de produto, URL) — o dreaming corrige as copias divergentes.

Path memoria: `$MEM_DIR/`

Detalhes completos: ler `reference.md` (mesma pasta).
