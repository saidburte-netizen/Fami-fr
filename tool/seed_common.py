"""Shared helpers for the Phone Master Pro seed generator."""
import uuid

NAMESPACE = uuid.UUID("5c7f0c39-8f1c-5b6e-9d7a-2a1b3c4d5e6f")
TS = "2026-12-28T00:00:00Z"


def uid(kind: str, key: str) -> str:
    """Deterministic UUID so bundled JSON and Supabase SQL share identical ids."""
    return str(uuid.uuid5(NAMESPACE, f"phone-master-pro:{kind}:{key}"))


def q(text, help_text, options, checkpoint=None):
    node = {
        "type": "question",
        "text": text,
        "help": help_text,
        "options": [{"label": label, "next": nxt} for label, nxt in options],
    }
    if checkpoint:
        node["checkpoint"] = checkpoint
    return node


def o(title, level, summary, actions, warnings=None, next_steps=None, requires_flash=False):
    return {
        "type": "outcome",
        "title": title,
        "level": level,  # info | caution | destructive | hardware
        "summary": summary,
        "actions": actions,
        "warnings": warnings or [],
        "next_steps": next_steps or [],
        "requires_flash": requires_flash,
    }


CHECKPOINT = "basic_checks"


def gate(initial_checks):
    """Every decision tree starts with a non-destructive baseline gate."""
    return q(
        "Have you completed the initial non-destructive checks for this symptom?",
        "Phone Master Pro never recommends flashing or destructive operations before basic hardware "
        "and data-preservation checks. If you have not done them yet, the assistant shows the checklist first.",
        [("Yes - checks completed", "q1"), ("Not yet - show me the checklist", "o_basics")],
        checkpoint=CHECKPOINT,
    )


def basics_outcome(initial_checks):
    return o(
        "Complete the basic checks first",
        "info",
        "Run these checks before any invasive step. They are free, reversible and protect customer data.",
        actions=initial_checks,
        next_steps=["When the checks are complete, restart the assistant and choose 'Yes - checks completed'."],
    )
