#!/usr/bin/env python3
"""Create a register-task-definition payload from the current ECS revision."""

import argparse
import json
from pathlib import Path


SERVER_MANAGED_FIELDS = {
    "taskDefinitionArn",
    "revision",
    "status",
    "requiresAttributes",
    "compatibilities",
    "registeredAt",
    "registeredBy",
    "deregisteredAt",
}


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--source", required=True, type=Path)
    parser.add_argument("--container", required=True)
    parser.add_argument("--image", required=True)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()

    definition = json.loads(args.source.read_text())
    if "taskDefinition" in definition:
        definition = definition["taskDefinition"]

    matching = [
        container
        for container in definition.get("containerDefinitions", [])
        if container.get("name") == args.container
    ]
    if len(matching) != 1:
        raise SystemExit(
            f"Expected exactly one container named {args.container!r}; found {len(matching)}."
        )

    matching[0]["image"] = args.image
    for key in SERVER_MANAGED_FIELDS:
        definition.pop(key, None)

    args.output.write_text(json.dumps(definition, indent=2) + "\n")


if __name__ == "__main__":
    main()
