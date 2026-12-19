"""readme-commands.py: the fenced command blocks of the README and the two guides, listed for the command test.

It runs nothing. On the tree it lists the README's three start lines first, as a shell block, and the powershell
blocks for Windows; a section that lost its commands fails.
"""

import json

from readme_helpers import line_of, edit, run, tree  # noqa: F401 (tree and complete_tree are fixtures)

FILES = ("README.md", "docs/JUDGES.md", "docs/INSTALL.md")
START = ["git clone https://github.com/MxSalata/contrast.git", "cd contrast", "docker compose up -d --wait",
         "# once it ends on Healthy lines, open http://localhost:8080/contrast/"]


def listed(root, *args):
    code, out = run("readme-commands.py", "list", *FILES, "--all", "--kind", "shell", "--kind", "powershell",
                    "--json", *args, cwd=root)
    assert code == 0, out
    return [json.loads(line) for line in out.splitlines()]


def test_the_tree_lists_the_start_lines_first(tree):
    blocks = listed(tree)
    first = blocks[0]
    assert (first["file"], first["kind"], first["lines"]) == ("README.md", "shell", START), first
    assert first["section"] == ["Run it yourself"], first


def test_the_tree_lists_shell_and_powershell_blocks_of_all_three_files(tree):
    blocks = listed(tree)
    assert {b["file"] for b in blocks} == set(FILES)
    assert {b["kind"] for b in blocks} == {"shell", "powershell"}
    windows = [b for b in blocks if b["kind"] == "powershell"]
    assert windows and all("findstr" in " ".join(b["lines"]) for b in windows if b["file"] == "README.md"), windows


def test_text_blocks_are_not_listed_as_commands(tree):
    blocks = listed(tree)
    assert not any(b["lines"] == ["contrast ready: open http://localhost:8080/contrast/"] for b in blocks)


def test_shell_prints_a_script_and_runs_nothing(tree):
    code, out = run("readme-commands.py", "shell", "README.md", "--section", "run it yourself", cwd=tree)
    assert code == 0, out
    lines = out.splitlines()
    assert lines[0] == "set -euo pipefail"
    assert lines[1].startswith("echo '>>> README.md line %d: Run it yourself'" % line_of(tree, "README.md", "```shell"))
    assert lines[2:] == START
    assert not (tree / "contrast").exists()


def test_powershell_prints_the_windows_lines(tree):
    code, out = run("readme-commands.py", "powershell", "docs/INSTALL.md", "--section", "six stages", cwd=tree)
    assert code == 0, out
    assert out.splitlines()[1] == 'docker compose logs --follow --no-log-prefix contrast | findstr /B /C:"contrast "'


def test_iris_prints_the_terminal_lines(tree):
    code, out = run("readme-commands.py", "iris", "docs/INSTALL.md", "--section", "with ipm", cwd=tree)
    assert code == 0, out
    lines = out.splitlines()
    wanted = ['zn "SC"', 'zpm "load /path/to/contrast/ -Dload=1"', 'do ##class(Contrast.Setup).Wait()']
    assert all(w in lines for w in wanted), out
    assert [lines.index(w) for w in wanted] == sorted(lines.index(w) for w in wanted), out


def test_a_section_that_lost_its_commands_fails(tree):
    edit(tree / "README.md", "```shell\ngit clone", "```text\ngit clone")
    code, out = run("readme-commands.py", "shell", "README.md", "--section", "run it yourself", cwd=tree)
    assert code == 1, out
    assert "no shell block under a heading matching" in out, out


def test_replace_says_what_was_not_word_for_word(tree):
    code, out = run("readme-commands.py", "shell", "README.md", "--section", "run it yourself",
                    "--replace", "https://github.com/MxSalata/contrast.git=/src", cwd=tree)
    assert code == 0, out
    assert "git clone /src" in out and "replaced 'https://github.com/MxSalata/contrast.git' with '/src'" in out, out


def test_a_bold_label_with_a_named_anchor_opens_a_section(tree):
    (tree / "probe.md").write_text('# Probe\n\n<a name="run-it-yourself"></a>**Run it yourself.** Words.\n\n'
                                   '```shell\nls\n```\n\n## Later\n\n```shell\npwd\n```\n', encoding="utf-8")
    code, out = run("readme-commands.py", "shell", "probe.md", "--section", "run it yourself", cwd=tree)
    assert code == 0, out
    lines = out.splitlines()
    assert lines[1] == "echo '>>> probe.md line 5: Probe / Run it yourself'", out
    assert lines[2:] == ["ls"], out
