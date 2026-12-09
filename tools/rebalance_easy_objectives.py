"""Calibrate selected later EASY case targets without changing moves."""
import json
from pathlib import Path

REVISION = 3
LEVELS = Path(__file__).resolve().parents[1] / "levels"
TARGETS = {56: 24, 82: 36, 92: 24, 381: 54}


def rebalance(data):
    level = int(data.get("level_id", 0))
    if level < 51 or data.get("difficulty") != "EASY":
        return False
    metadata = data.setdefault("metadata", {})
    previous_revision = int(metadata.get("objective_balance_revision", 0))
    if previous_revision == REVISION:
        return False
    if previous_revision != 1 and level not in TARGETS:
        return False
    objectives = data.get("objectives", [])
    if not objectives or objectives[0].get("type") != "COLLECT_ITEMS":
        return False
    objective = objectives[0]
    amount = int(metadata.pop("objective_balance_base_amount", objective.get("amount", 0)))
    metadata.pop("objective_balance_revision", None)
    objective["amount"] = amount
    target = TARGETS.get(level)
    if target is not None and amount > 0:
        objective["amount"] = target
        metadata["objective_balance_revision"] = REVISION
        metadata["objective_balance_base_amount"] = amount
    return True


if __name__ == "__main__":
    changed = 0
    for path in sorted(LEVELS.glob("level*.json")):
        data = json.loads(path.read_text(encoding="utf-8"))
        if rebalance(data):
            path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
            changed += 1
    print(f"Rebalanced {changed} later EASY objectives; move counts unchanged.")
