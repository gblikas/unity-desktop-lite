#!/bin/bash
self=$(readlink -f "${BASH_SOURCE[0]}")
here=$(dirname "${self}")
subject=$(readlink -f "${1:-${here}/../scripts/check-tree.sh}")
vendored=unity-2022/2022.3.11f1/.devcontainer/install.sh
pristine=${here}/../../${vendored}
document='documents live in README files, issues and pull requests, not in the tree'
no_rule='there is no comment rule for this kind of file, add one to .github/scripts/check-tree.sh'
not_text='is not a text file, so its lines cannot be checked'
. "${here}/lib.sh"

mapfile -t repo_env < <(git rev-parse --local-env-vars)
unset GITHUB_ACTIONS "${repo_env[@]}"
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
work=$(mktemp -d) || exit 1
trap 'rm -rf "${work}"' EXIT
export GIT_CEILING_DIRECTORIES=${work}
export TMPDIR=${work}/tmp
mkdir "${TMPDIR}"

new() {
    R=$(mktemp -d "${work}/repo.XXXXXX") || exit 1
    git -C "${R}" init -q -b main
    git -C "${R}" config user.name tester
    git -C "${R}" config user.email tester@example.com
}

put() {
    mkdir -p "$(dirname "${R}/$1")"
    printf '%s\n' "${@:2}" > "${R}/$1"
    git -C "${R}" add -- "$1"
}

fill() {
    seq "$2" > "${R}/$1"
    git -C "${R}" add -- "$1"
}

commit() {
    git -C "${R}" commit -q -m "$1"
}

run() {
    OUT=$(cd "${R}" && "$@" 2>&1 < /dev/null)
    RC=$?
}

check() {
    run bash "${subject}" "$@"
}

only() {
    new
    put "$@"
    check
}

line() {
    if grep -q -F -x -e "$2" <<< "${OUT}"; then
        ok "$1"
    else
        bad "$1 (expected the line: $2)"
    fi
}

lines() {
    local seen
    seen=$(printf '%s' "${OUT}" | grep -c '')
    if [ "${seen}" -eq "$2" ]; then
        ok "$1"
    else
        bad "$1 (expected $2 lines of output, saw ${seen})"
    fi
}

echo "1. a clean tree"
new
put tool.sh '#!/bin/bash' 'echo hello'
put Dockerfile 'FROM scratch' 'COPY tool.sh /'
put .github/workflows/ci.yml 'name: ci' 'on: push'
put config.json '{' '  "name": "demo"' '}'
put .gitignore '*.log'
put README.md '# Title' 'Text.'
put sub/README.md '# Sub'
put .claude/CLAUDE.md '# Rules'
put .github/ISSUE_TEMPLATE/bug_report.md '# Bug'
put LICENSE '# every line of this LICENSE' '# starts like a comment'
printf 'GIF89a\0\1\2' > "${R}/pixel.gif"
git -C "${R}" add pixel.gif
check
rc "a tree of clean files, documents in their places, a LICENSE full of # lines and a binary file passes" 0
line "the summary counts the files checked, the exempt ones and the binary ones" "check-tree: no violations (files checked: 9, exempt: 1, binary: 1)"
lines "the summary is the only output" 1

echo "2. comment lines that start with #"
for path in tool.sh Dockerfile sub/dir/Dockerfile ci.yml conf.yaml .gitignore sub/.gitignore .gitattributes .dockerignore .editorconfig; do
    only "${path}" '*.tmp' '# note'
    rc "${path}: a comment line fails" 1
    line "${path}: the output names path:line" "${path}:2: comment line"
done
only tool.sh '#!/bin/bash' '#!/bin/bash' '    # after spaces' $'\t# after a tab' 'echo hello # text' 'hash="#"' '#' 8 9 '#!/bin/bash'
line "#! on line 2 fails" "tool.sh:2: comment line"
line "a comment indented with spaces fails" "tool.sh:3: comment line"
line "a comment indented with a tab fails" "tool.sh:4: comment line"
line "a line that is only # fails" "tool.sh:7: comment line"
line "#! on line 10 fails, although 10 starts with 1" "tool.sh:10: comment line"
lines "the shebang on line 1 and code followed by # text are not reported" 5
only tool.sh '#!/bin/bash' 'echo hello'
rc "a shebang on line 1 passes" 0
only tool.sh 'echo hello # text' 'hash="#"'
rc "code followed by # text passes: only whole lines count, nothing is parsed" 0
only tool.sh ' #!/bin/bash'
line "line 1 with a blank before #! does not start with #! and fails" "tool.sh:1: comment line"
only README.md '# Title' '    # indented'
rc "a Markdown heading is not a comment line" 0
new
put tool.sh $'\342\200\203# after an em space'
run env LC_ALL=C.UTF-8 bash "${subject}"
rc "only ASCII blanks count as blanks before #, in every locale" 0

echo "3. comment lines in JSON"
only a.json '{' '// note' '  /* note */' '  "url": "https://example.com/a"' $'\t// after a tab' '//' '/*' '}'
line "a // line fails" "a.json:2: comment line"
line "an indented /* line fails" "a.json:3: comment line"
line "a // line indented with a tab fails" "a.json:5: comment line"
line "a line that is only // fails" "a.json:6: comment line"
line "a line that is only /* fails" "a.json:7: comment line"
lines "the other lines are not reported" 5
only a.json '{' '  "url": "https://example.com/a",' '  "glob": "src/*.c",' '  "list": [' '    "//cdn.example.com/b"' '  ]' '}'
rc "a URL inside a string passes" 0

echo "4. documents"
new
put docs/notes.md 'Notes.'
put CHANGELOG.md 'Changes.'
put CLAUDE.md 'Rules.'
put sub/.claude/CLAUDE.md 'Rules.'
put .github/ISSUE_TEMPLATE/deeper/form.md 'Form.'
put lower/readme.md 'In lower case.'
put README-roadmap.md 'Plans.'
put docs/OLD-README.md 'Old.'
put .claude/notes.md 'Notes.'
put sub/.github/ISSUE_TEMPLATE/form.md 'Form.'
put README.md 'Top.'
put sub/dir/README.md 'Sub.'
put .claude/CLAUDE.md 'Rules.'
put .github/ISSUE_TEMPLATE/bug_report.md 'Bug.'
check
rc "documents outside the allowed places fail" 1
line "docs/notes.md fails" "docs/notes.md: ${document}"
line "CHANGELOG.md fails" "CHANGELOG.md: ${document}"
line "CLAUDE.md outside .claude fails" "CLAUDE.md: ${document}"
line "a .claude directory below the top does not count" "sub/.claude/CLAUDE.md: ${document}"
line "an issue template sits directly under .github/ISSUE_TEMPLATE" ".github/ISSUE_TEMPLATE/deeper/form.md: ${document}"
line "README.md is spelled in capitals" "lower/readme.md: ${document}"
line "a name that only starts with README fails" "README-roadmap.md: ${document}"
line "a name that only ends in README.md fails" "docs/OLD-README.md: ${document}"
line "CLAUDE.md is the only document allowed in .claude" ".claude/notes.md: ${document}"
line "a .github directory below the top does not count either" "sub/.github/ISSUE_TEMPLATE/form.md: ${document}"
lines "README.md in any directory, .claude/CLAUDE.md and an issue template are not reported" 10

echo "5. kinds of file without a comment rule, and files that are not text"
new
put notes.txt 'Text.'
put tool.py 'print(1)'
put Makefile 'all:'
put sub/LICENSE 'Terms.'
put LICENSE.txt 'Terms.'
put photo.png 'Text.'
: > "${R}/.gitkeep"
git -C "${R}" add .gitkeep
check
rc "unknown kinds fail" 1
line "notes.txt has no comment rule" "notes.txt: ${no_rule}"
line "tool.py has no comment rule" "tool.py: ${no_rule}"
line "Makefile has no comment rule" "Makefile: ${no_rule}"
line "only the LICENSE at the top is exempt" "sub/LICENSE: ${no_rule}"
line "a name that only starts with LICENSE is not exempt" "LICENSE.txt: ${no_rule}"
line "a text file is text although it is called .png" "photo.png: ${no_rule}"
line "an empty file is a text file and needs a rule too" ".gitkeep: ${no_rule}"
lines "each is reported once" 7
new
mkdir "${R}/docs"
for path in blob.sh blob.yml blob.json Dockerfile .gitignore README.md docs/notes.md pixel.gif; do
    printf '#!/bin/bash\n# note\n\0\n' > "${R}/${path}"
    git -C "${R}" add -- "${path}"
done
check
rc "a NUL byte does not take a file out of the check when its name has a rule" 1
for path in blob.sh blob.yml blob.json Dockerfile .gitignore README.md docs/notes.md; do
    line "${path}: a file that is not text fails" "${path}: ${not_text}"
done
lines "each is one violation, and a binary file of a kind without a rule is skipped" 7
new
fill late.sh 200000
printf '\0\n# note\n' >> "${R}/late.sh"
check
line "a NUL byte far behind the first line does not hide the comment lines after it" "late.sh:200002: comment line"

echo "6. length"
new
fill limit.sh 400
check
rc "400 lines pass" 0
new
fill LICENSE 401
check
rc "a long LICENSE passes" 0
new
fill over.sh 401
fill README.md 401
fill big.json 401
fill tail.sh 400
printf 'the last line has no line break' >> "${R}/tail.sh"
check
rc "401 lines fail" 1
line "the violation states the count and the limit" "over.sh: 401 lines, the limit is 400"
line "the limit holds for Markdown too" "README.md: 401 lines, the limit is 400"
line "the limit holds for JSON too" "big.json: 401 lines, the limit is 400"
line "a last line without a line break counts, as awk counts it" "tail.sh: 401 lines, the limit is 400"
new
fill big.txt 401
check
line "the limit holds for a kind of file without a comment rule too" "big.txt: 401 lines, the limit is 400"

echo "7. the vendored install script"
new
mkdir -p "${R}/${vendored%/*}" "${R}/other"
cp "${pristine}" "${R}/${vendored}"
git -C "${R}" add -- "${vendored}"
check
rc "the real script at its own path passes" 0
line "and is counted as exempt" "check-tree: no violations (files checked: 0, exempt: 1, binary: 0)"
cp "${pristine}" "${R}/other/install.sh"
git -C "${R}" add other/install.sh
check
line "the same script at another path fails for its comment lines" "other/install.sh:2: comment line"
has "and for its length" " lines, the limit is 400"
hasnt "while nothing is reported for the one at its own path" "${vendored}"
git -C "${R}" rm -q --cached other/install.sh
{ printf 'X'; tail -c +2 "${pristine}"; } > "${R}/${vendored}"
check
rc "with one byte changed it fails" 1
line "the violation says that it is exempt only while unchanged" "${vendored}: differs from the vendored copy and is exempt only while unchanged (its SHA-256 is pinned in .github/scripts/check-tree.sh)"
lines "a changed copy is one violation, not one per comment line" 1

echo "8. allowed comment lines"
entry='allowed_comments=("tool.sh:# kept: on purpose")'
allowing=${work}/allowing.sh
sed "s|^allowed_comments=()\$|${entry}|" "${subject}" > "${allowing}"
yes_ "a copy of the script allows one comment line of tool.sh" 'grep -q -x -F -e "${entry}" "${allowing}"'
only tool.sh '#!/bin/bash' '# kept: on purpose' 'echo hello'
rc "the script itself reports that line" 1
run bash "${allowing}"
rc "the copy passes it" 0
put tool.sh '#!/bin/bash' '# kept: on purpose' '# another' '  # kept: on purpose' '# kept: on purpose, almost'
put other.sh '# kept: on purpose'
run bash "${allowing}"
line "another comment line in the same file still fails" "tool.sh:3: comment line"
line "the allowed text after blanks fails: the whole line must match" "tool.sh:4: comment line"
line "the allowed text followed by more fails" "tool.sh:5: comment line"
line "the allowed text in another file fails" "other.sh:1: comment line"
lines "the allowed line itself is not reported" 4

echo "9. governing files"
new
put tool.sh '#!/bin/bash' 'echo one'
put .github/workflows/ci.yml 'name: one'
put .github/workflows/old.yml 'name: old'
put sub/.github/nested.yml 'name: one'
commit base
git -C "${R}" branch base
put tool.sh '#!/bin/bash' 'echo two'
put sub/.github/nested.yml 'name: two'
commit later
printf 'name: not committed\n' > "${R}/.github/workflows/ci.yml"
run env GITHUB_ACTIONS=true bash "${subject}" base
rc "changes outside .github and .claude at the top pass" 0
lines "they print no heading and no notice, and neither does a governing change that is not committed" 1
git -C "${R}" checkout -q base
put .github/workflows/ci.yml 'name: the base moved on'
commit "the base moves on"
git -C "${R}" checkout -q main
check base
lines "what the base changed after the branch point is not listed: the comparison starts at the merge base" 1
put .github/workflows/ci.yml 'name: two'
commit governing
check base
rc "a governing change is information, not a violation" 0
line "a heading announces the governing files" "Governing files changed:"
line "the file changed under .github is listed" "  .github/workflows/ci.yml"
lines "files changed elsewhere are not listed, and outside GitHub Actions there is no notice" 3
run env GITHUB_ACTIONS=false bash "${subject}" base
lines "GITHUB_ACTIONS=false prints no notice either: only the value true counts" 3
run env GITHUB_ACTIONS=true bash "${subject}" base
line "in GitHub Actions a notice names the file" "::notice title=Governing files changed::.github/workflows/ci.yml"
check
lines "without a base ref nothing is compared" 1
check no-such-ref
rc "an unknown base ref exits 1" 1
has "and the output says why" "cannot compare HEAD with no-such-ref"
check base other
rc "a second argument is refused" 1
check --output=leak
rc "a base ref that looks like an option is refused" 1
yes_ "and git did not take it for an option" '[ -z "$(git -C "${R}" status --porcelain)" ]'
put .claude/CLAUDE.md 'Rules.'
put '.github/100% done.yml' '# note'
git -C "${R}" mv .github/workflows/old.yml .github/workflows/new.yml
commit more
run env GITHUB_ACTIONS=true bash "${subject}" base
rc "a comment line in a governing file is still a violation" 1
line "it is reported as well as the list" ".github/100% done.yml:1: comment line"
line "a file under .claude is listed" "  .claude/CLAUDE.md"
line "a moved file is listed under its new name" "  .github/workflows/new.yml"
line "and under its old name" "  .github/workflows/old.yml"
line "the notice separates paths with commas and writes % as %25" "::notice title=Governing files changed::.claude/CLAUDE.md, .github/100%25 done.yml, .github/workflows/ci.yml, .github/workflows/new.yml, .github/workflows/old.yml"

echo "10. several violations and unusual paths"
new
put 'my dir/my tool.sh' 'echo hello' '# note'
put a.json '// note'
put docs/notes.md 'Notes.'
put notes.txt 'Text.'
fill a=b.yml 401
put $'line\nbreak.sh' '# note'
put -n.sh '# note'
check
rc "several violations exit 1" 1
line "a path with a space works" "my dir/my tool.sh:2: comment line"
line "a path that looks like an option works" "-n.sh:1: comment line"
line "the JSON comment is reported" "a.json:1: comment line"
line "the document is reported" "docs/notes.md: ${document}"
line "the unknown kind is reported" "notes.txt: ${no_rule}"
line "the long file is reported, and its path may look like an assignment" "a=b.yml: 401 lines, the limit is 400"
line "a line break in a path is printed as ? so that every violation is one line" "line?break.sh:1: comment line"
lines "all seven are reported and nothing else" 7
OUT=$(cd "${R}" && bash "${subject}" 2> /dev/null)
lines "violations are printed on standard output" 7

echo "11. which files are checked"
new
check
line "a repository without tracked files passes" "check-tree: no violations (files checked: 0, exempt: 0, binary: 0)"
put tool.sh '#!/bin/bash' 'echo hello'
put sub/README.md 'Sub.'
put gone.txt 'Text.'
rm "${R}/gone.txt"
printf 'Text.\n' > "${R}/untracked.txt"
ln -s sub "${R}/link"
git -C "${R}" add link
check
line "a tracked path that no longer exists, a tracked link to a directory and an untracked file are skipped" "check-tree: no violations (files checked: 2, exempt: 0, binary: 0)"
check ''
rc "an empty base ref is no base ref, also before the first commit" 0
printf '# added after git add\n' >> "${R}/tool.sh"
OUT=$(cd "${R}/sub" && bash "${subject}" 2>&1)
RC=$?
rc "a tracked file is checked as it is in the working tree" 1
line "started in a subdirectory, the whole repository is checked and paths start at its top" "tool.sh:3: comment line"
chmod 000 "${R}/tool.sh"
unread='check-tree: cannot read tool.sh'
if [ -r "${R}/tool.sh" ]; then
    unread='tool.sh:3: comment line'
fi
check
rc "a tracked file without read permission does not pass" 1
line "the output says that it cannot be read, or reports its comment line when the user is root and reads it all the same" "${unread}"
OUT=$(cd "${work}" && GIT_CEILING_DIRECTORIES=${work%/*} bash "${subject}" 2>&1)
RC=$?
rc "outside a git work tree the check fails" 1
has "and says so" "not inside a git work tree"
printf 'not an index' > "${R}/.git/index"
check
rc "when git cannot list the tracked files the check fails" 1
has "and says so instead of calling an empty list clean" "cannot list the tracked files"
new
run env TMPDIR="${work}/missing" bash "${subject}"
rc "without a place for its list of tracked files the check fails" 1
has "and says so" "cannot create a temporary file"
yes_ "no run of the check has left a file behind in TMPDIR" '[ -z "$(ls -A "${TMPDIR}")" ]'

echo "12. the check checks itself"
new
mkdir -p "${R}/.github/scripts" "${R}/.github/tests"
cp "${subject}" "${R}/.github/scripts/check-tree.sh"
cp "${self}" "${here}/lib.sh" "${R}/.github/tests/"
git -C "${R}" add .github
check
rc "the script, this test and lib.sh pass" 0
line "all three were checked" "check-tree: no violations (files checked: 3, exempt: 0, binary: 0)"

finish
