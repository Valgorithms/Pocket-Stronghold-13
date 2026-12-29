# Grading Ada's decisions for a fortress

`cases.json` holds situations a fortress can be in and what a sound answer looks like: what to build or
lean on next (plan), and what to say and do when a player talks to the dwarves (talk).

The prompts are the game's own. The unit test `ada_prompts` makes them with the game's code and compares
them with `prompts.json`, so after a change to the prompts or the cases it fails and writes the new ones
to `data/ada_prompts.json`; copy that file here.

Run the grader against an Ollama server:

    python3 tests/ada_eval/run.py --variant first --url http://127.0.0.1:11434 --model civ13-help-qwen3-8b

- `--split train` is for tuning the prompts, `--split test` for the score to report.
- `--reps 3` asks everything three times, `--only name` runs one case, `--show` prints the prompts without asking.
- `--regrade` grades the saved answers again without asking.
- `--civ13 <checkout>` takes the address and the token's name from Civ13's Player Help settings.

Answers and scores go to `data/ada_eval/<variant>/`, which stays out of commits.
