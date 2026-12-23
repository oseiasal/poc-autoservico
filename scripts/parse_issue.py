#!/usr/bin/env python3
"""
parse_issue.py — Converte o body de uma GitHub Issue Form em JSON de pedido.

Uso:
  python3 scripts/parse_issue.py \
    --type ec2 \
    --issue-number 42 \
    --requester "oseiasal" \
    --body-file /tmp/issue_body.txt \
    --output orders/ec2/worker-worker-prod-42.json
"""

import argparse
import json
import re
import sys
from datetime import datetime, timezone


# Mapeamento: label do form → chave JSON
# Chaves comuns a todos os recursos
COMMON_FIELDS = {
    "Nome do recurso": "name",
    "Nome da VPC": "name",
    "Nome da subnet": "name",
    "Nome da função": "name",
    "Ambiente": "environment",
    "Justificativa": "justification",
}

# Chaves específicas por tipo de recurso
FIELD_MAP = {
    "ec2": {
        **COMMON_FIELDS,
        "Tipo de instância": "instance_type",
        "Sistema Operacional": "os",
        "VPC ID": "vpc_id",
        "Subnet ID": "subnet_id",
        "IP Público": "assign_public_ip",
        "Key Pair": "key_pair",
    },
    "vpc": {
        **COMMON_FIELDS,
        "CIDR Block": "cidr_block",
        "Zonas de Disponibilidade": "availability_zones",
        "NAT Gateway": "nat_gateway",
    },
    "subnet": {
        **COMMON_FIELDS,
        "VPC ID": "vpc_id",
        "CIDR Block": "cidr_block",
        "Availability Zone": "availability_zone",
        "Tipo": "subnet_type",
    },
    "lambda": {
        **COMMON_FIELDS,
        "Runtime": "runtime",
        "Memória (MB)": "memory_mb",
        "Timeout (segundos)": "timeout_seconds",
        "VPC": "vpc_enabled",
        "VPC ID (se VPC = true)": "vpc_id",
        "Subnet IDs (se VPC = true)": "subnet_ids",
    },
}

# Transformações de valor pós-parse
VALUE_TRANSFORMS = {
    "assign_public_ip": lambda v: v.lower() == "true",
    "vpc_enabled": lambda v: v.lower() == "true",
    "availability_zones": lambda v: int(v),
    "memory_mb": lambda v: int(v),
    "timeout_seconds": lambda v: int(v),
    "subnet_ids": lambda v: [s.strip() for s in v.split(",") if s.strip()],
}


def parse_body(body: str, resource_type: str) -> dict:
    """
    Parseia o body da issue (formato GitHub Form markdown) em um dict.

    O GitHub Form gera blocos assim:
        ### Label do Campo

        valor do campo

    Campos vazios ficam como '_No response_'.
    """
    field_map = FIELD_MAP.get(resource_type)
    if not field_map:
        print(f"[erro] Tipo de recurso desconhecido: {resource_type}", file=sys.stderr)
        sys.exit(1)

    # Divide em blocos h3
    sections = re.split(r"^### ", body, flags=re.MULTILINE)
    result = {}

    for section in sections:
        if not section.strip():
            continue

        lines = section.strip().splitlines()
        label = lines[0].strip()
        value_lines = lines[1:]

        # Remove linhas vazias iniciais/finais
        value = "\n".join(value_lines).strip()

        # Ignora campos sem resposta
        if not value or value == "_No response_":
            continue

        json_key = field_map.get(label)
        if not json_key:
            # Campo não mapeado — inclui mesmo assim com label normalizado
            json_key = re.sub(r"[^a-z0-9]+", "_", label.lower()).strip("_")

        # Aplica transformação de tipo se existir
        transform = VALUE_TRANSFORMS.get(json_key)
        if transform:
            try:
                value = transform(value)
            except (ValueError, AttributeError):
                pass  # mantém como string se a transformação falhar

        result[json_key] = value

    return result


def build_order(parsed: dict, resource_type: str, issue_number: int, requester: str) -> dict:
    """Monta o JSON final do pedido com metadados."""
    return {
        "schema_version": "1",
        "type": resource_type,
        "issue_number": issue_number,
        "requested_by": requester,
        "requested_at": datetime.now(timezone.utc).isoformat(),
        "status": "pending",
        **parsed,
    }


def main():
    parser = argparse.ArgumentParser(description="Converte Issue Form em JSON de pedido")
    parser.add_argument("--type", required=True, choices=["ec2", "vpc", "subnet", "lambda"])
    parser.add_argument("--issue-number", required=True, type=int)
    parser.add_argument("--requester", required=True)
    parser.add_argument("--body-file", required=True, help="Arquivo com o body da issue")
    parser.add_argument("--output", required=True, help="Caminho do JSON de saída")
    args = parser.parse_args()

    with open(args.body_file, "r", encoding="utf-8") as f:
        body = f.read()

    parsed = parse_body(body, args.type)

    if "name" not in parsed:
        print("[erro] Campo 'name' não encontrado no body da issue.", file=sys.stderr)
        sys.exit(1)

    order = build_order(parsed, args.type, args.issue_number, args.requester)

    with open(args.output, "w", encoding="utf-8") as f:
        json.dump(order, f, indent=2, ensure_ascii=False)
        f.write("\n")

    print(f"[ok] JSON gerado em {args.output}")
    print(json.dumps(order, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
