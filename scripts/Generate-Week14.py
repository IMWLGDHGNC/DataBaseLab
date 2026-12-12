"""Submit one Week 14 prompt to the configured, signed-in Codex CLI."""
import argparse
import json
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DOCS = ROOT / "docs/week14"
SCHEMA = {
    "type": "object",
    "properties": {
        "queries": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {key: {"type": "string"} for key in ("id", "sql", "rationale")},
                "required": ["id", "sql", "rationale"],
                "additionalProperties": False,
            },
        },
    },
    "required": ["queries"],
    "additionalProperties": False,
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("round", type=int, choices=(1, 2))
    parser.add_argument("--model", default="gpt-6.2-sol")
    parser.add_argument("--codex", default="codex")
    parser.add_argument("--output", type=Path, default=ROOT / "output/week14")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    stem = args.output / f"round-{args.round}"
    sql_path, raw_path = stem.with_suffix(".sql"), stem.with_suffix(".json")
    if sql_path.exists() or raw_path.exists():
        parser.error(f"Round {args.round} already exists in the output directory. Choose a new --output.")
    template = "prompt-initial.md" if args.round == 1 else "prompt-revised.md"
    questions = re.findall(r"^(Q\d{2})\. (.+)$", (DOCS / "questions.md").read_text(encoding="utf-8"), re.M)
    prompt = "\n\n".join((
        (DOCS / template).read_text(encoding="utf-8").strip(),
        (DOCS / "schema-context.md").read_text(encoding="utf-8").strip(),
        "问题\n" + "\n".join(f"{case}. {question}" for case, question in questions),
    ))
    with tempfile.TemporaryDirectory(prefix="week14-") as location:
        schema_file = Path(location) / "response.schema.json"
        response_file = Path(location) / "response.json"
        schema_file.write_text(json.dumps(SCHEMA), encoding="utf-8")
        log_path = stem.with_name(stem.name + "-cli.log")
        with log_path.open("wb") as diagnostics:
            completed = subprocess.run(
                [args.codex, "-a", "never", "exec", "--ephemeral", "--ignore-user-config",
                 "--sandbox", "read-only", "--skip-git-repo-check", "--model", args.model,
                 "--output-schema", str(schema_file), "--output-last-message", str(response_file), "-"],
                cwd=location, input=prompt, encoding="utf-8", stdout=subprocess.DEVNULL,
                stderr=diagnostics, timeout=300,
            )
        if completed.returncode:
            raise SystemExit(f"Codex exited with code {completed.returncode}. See the local CLI log.")
        raw = response_file.read_text(encoding="utf-8")
    queries = json.loads(raw)["queries"]
    if [query["id"] for query in queries] != [case for case, _ in questions]:
        raise ValueError("The response must contain every question ID once and in order.")
    if any(not item["sql"].strip() or re.search(r"(?m)^-- Q\d{2}\s*$", item["sql"]) for item in queries):
        raise ValueError("The response contains an empty query or a reserved question delimiter.")
    raw_path.write_text(raw, encoding="utf-8")
    sections = [
        f"-- {query['id']}\n"
        f"-- Model: {' '.join(query['rationale'].split())}\n"
        f"{query['sql'].strip()}" for query in queries
    ]
    sql_path.write_text("\n\n".join(sections) + "\n", encoding="utf-8")
    print(f"ROUND_{args.round}_GENERATED {len(queries)} {args.model}")


if __name__ == "__main__":
    main()
