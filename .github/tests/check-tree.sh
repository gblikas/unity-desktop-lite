#!/bin/bash
self=$(readlink -f "${BASH_SOURCE[0]}")
here=$(dirname "${self}")
subject=$(readlink -f "${1:-${here}/../scripts/check-tree.sh}")
vendored=unity-2022/2022.3.11f1/.devcontainer/install.sh
pristine=${here}/../../${vendored}
document='documents live in files named README.md, in issues and in pull requests, not in the tree'
no_rule='there is no rule for this kind of file, add one to .github/scripts/check-tree.sh'
not_text='is not a text file, so its lines cannot be checked'
not_regular='is a symbolic link, a submodule or a directory where a file is tracked, and the rules are checked in regular files only'
. "${here}/lib.sh"
. "${here}/check-tree-lib.sh"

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
printf 'GIF89a\0\1\2' | tee "${R}/pixel.gif" "${R}/pixel.png" "${R}/pixel.jpg" > "${R}/pixel.jpeg"
: > "${R}/empty.sh"
git -C "${R}" add pixel.gif pixel.png pixel.jpg pixel.jpeg empty.sh
check
rc "a tree of clean files, an empty file, documents in their places, a LICENSE full of # lines and a binary file under each of the four image endings passes" 0
line "the summary counts the files checked, the exempt ones and the binary ones" "check-tree: no violations (files checked: 10, exempt: 1, binary: 4)"
lines "the summary is the only output" 1

echo "2. comment lines that start with #"
for path in tool.sh Dockerfile sub/dir/Dockerfile ci.yml conf.yaml .gitignore sub/.gitignore .gitattributes .dockerignore; do
    only "${path}" '*.tmp' '# note'
    rc "${path}: a comment line fails" 1
    line "${path}: the output names path:line" "${path}:2: comment line"
done
only tool.sh '#!/bin/bash' '#!/bin/bash' '    # after spaces' $'\t# after a tab' 'echo hello # text' 'hash="#"' '#' 8 9 '#!/bin/bash' $'\f# after a form feed'
line "#! on line 2 fails" "tool.sh:2: comment line"
line "a comment indented with spaces fails" "tool.sh:3: comment line"
line "a comment indented with a tab fails" "tool.sh:4: comment line"
line "a line that is only # fails" "tool.sh:7: comment line"
line "#! on line 10 fails, although 10 starts with 1" "tool.sh:10: comment line"
line "a comment after a form feed fails: every ASCII white-space character before # counts" "tool.sh:11: comment line"
lines "the shebang on line 1 and code followed by # text are not reported" 6
only tool.sh '#!/bin/bash' 'echo hello'
rc "a shebang on line 1 passes" 0
only tool.sh 'echo hello # text' 'hash="#"'
rc "code followed by # text passes: only whole lines count, nothing is parsed" 0
only tool.sh ' #!/bin/bash'
line "line 1 with a blank before #! does not start with #! and fails" "tool.sh:1: comment line"
only tool.sh '# !/bin/bash'
line "line 1 with a blank between # and ! fails too" "tool.sh:1: comment line"
only .gitignore '#!/bin/bash' '*.tmp'
line "#! on line 1 is a shebang in a shell script only: in any other file it is a comment line" ".gitignore:1: comment line"
only README.md '# Title' '    # indented'
rc "a Markdown heading is not a comment line" 0
new
put tool.sh $'\342\200\203# after an em space'
run env LC_ALL=C.UTF-8 bash "${subject}"
rc "only ASCII blanks count as blanks before #, in every locale" 0

echo "3. comment lines in JSON"
only a.json '{' '// note' '  /* note */' '  "url": "https://example.com/a"' $'\t// after a tab' '//' '/*' $'\f// after a form feed' '}'
line "a // line fails" "a.json:2: comment line"
line "an indented /* line fails" "a.json:3: comment line"
line "a // line indented with a tab fails" "a.json:5: comment line"
line "a line that is only // fails" "a.json:6: comment line"
line "a line that is only /* fails" "a.json:7: comment line"
line "a // line after a form feed fails" "a.json:8: comment line"
lines "the other lines are not reported" 6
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

echo "5. kinds of file without a rule, and files that are not text"
new
put notes.txt 'Text.'
put tool.py 'print(1)'
put Makefile 'all:'
put sub/LICENSE 'Terms.'
put LICENSE.txt 'Terms.'
put photo.png 'Text.'
put Dockerfile.dev 'FROM scratch'
put .editorconfig 'root = true'
: > "${R}/.gitkeep"
printf '%%PDF-1.7\n\0\n' > "${R}/design.pdf"
printf 'Text.\n\0\n' > "${R}/hidden.txt"
git -C "${R}" add .gitkeep design.pdf hidden.txt
check
rc "unknown kinds fail" 1
line "notes.txt has no rule" "notes.txt: ${no_rule}"
line "tool.py has no rule" "tool.py: ${no_rule}"
line "Makefile has no rule" "Makefile: ${no_rule}"
line "a binary file that is not an image has no rule either" "design.pdf: ${no_rule}"
line "a NUL byte does not hide a text file of a kind without a rule" "hidden.txt: ${no_rule}"
line "only the LICENSE at the top is exempt" "sub/LICENSE: ${no_rule}"
line "a name that only starts with LICENSE is not exempt" "LICENSE.txt: ${no_rule}"
line "a text file is text although it is called .png" "photo.png: ${no_rule}"
line "a name that only starts with Dockerfile has no rule" "Dockerfile.dev: ${no_rule}"
line ".editorconfig has no rule: a comment line there can start with ; as well as with #" ".editorconfig: ${no_rule}"
line "an empty file needs a rule too" ".gitkeep: ${no_rule}"
lines "each is reported once" 11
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
lines "each is one violation, and an image is skipped" 7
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
line "the limit holds for a kind of file without a rule too" "big.txt: 401 lines, the limit is 400"

echo "7. the vendored install script"
new
second=unity-6000/6000.0.23f1/.devcontainer/install.sh
deeper=${vendored%/*}/deeper/.devcontainer/install.sh
mkdir -p "${R}/${second%/*}" "${R}/x/${vendored%/*}" "${R}/${deeper%/*}"
cp "${pristine}" "${R}/${vendored}"
cp "${pristine}" "${R}/${second}"
git -C "${R}" add -- "${vendored}" "${second}"
put "${vendored%/*}/unity-install.sh" '#!/bin/bash' 'echo install'
check
rc "the real script passes in its own folder and in the folder of a second Unity version" 0
line "each copy is counted as exempt, and another script beside one is checked like any file" "check-tree: no violations (files checked: 1, exempt: 2, binary: 0)"
cp "${pristine}" "${R}/x/${vendored}"
cp "${pristine}" "${R}/${deeper}"
git -C "${R}" add -- "x/${vendored}" "${deeper}"
check
line "the same script below another folder fails for its comment lines: the path has to start with the version folder" "x/${vendored}:2: comment line"
line "and so does one in a folder further down: the path has to be the version folder, .devcontainer and the file" "${deeper}:2: comment line"
has "and for its length" " lines, the limit is 400"
yes_ "while nothing is reported for the two in their version folders" '! grep -q -v -e "^x/" -e "/deeper/" <<< "${OUT}"'
git -C "${R}" rm -q --cached "x/${vendored}" "${deeper}"
{ printf 'X'; tail -c +2 "${pristine}"; } > "${R}/${second}"
check
rc "with one byte changed it fails" 1
line "the violation says that it is exempt only while unchanged" "${second}: differs from the vendored copy and is exempt only while unchanged (its SHA-256 is pinned in .github/scripts/check-tree.sh)"
lines "a changed copy is one violation, not one per comment line" 1

echo "8. allowed comment lines"
entry='"tool.sh:# kept: # on purpose"'
allowing=${work}/allowing.sh
sed "s|^allowed_comments=(|&${entry} |" "${subject}" > "${allowing}"
yes_ "a copy of the script allows one more comment line, of tool.sh, whatever the list holds already" 'grep -q -F -e "allowed_comments=(${entry} " "${allowing}"'
only tool.sh '#!/bin/bash' '# kept: # on purpose' 'echo hello'
rc "the script itself reports that line" 1
run bash "${allowing}"
rc "the copy passes it, although the line contains a colon and a second #" 0
put tool.sh '#!/bin/bash' '# kept: # on purpose' '# on purpose' '  # kept: # on purpose' '# kept: # on purpose, almost'
put other.sh '# kept: # on purpose'
put sub/tool.sh '# kept: # on purpose'
run bash "${allowing}"
line "a comment line that is only the end of the allowed text still fails" "tool.sh:3: comment line"
line "the allowed text after blanks fails: the whole line must match" "tool.sh:4: comment line"
line "the allowed text followed by more fails" "tool.sh:5: comment line"
line "the allowed text in another file fails" "other.sh:1: comment line"
line "the allowed text in a file of the same name in another folder fails: the whole path must match" "sub/tool.sh:1: comment line"
lines "the allowed line itself is not reported" 5
sed "s|^allowed_comments=(|&\"other.sh:# kept: # on purpose\" |" "${allowing}" > "${work}/allowing-two.sh"
run bash "${work}/allowing-two.sh"
lines "a copy with a second entry passes the line of other.sh too and still passes the line of tool.sh: every entry of the list counts" 4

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
put .mcp.json '{}'
put sub/.mcp.json '{}'
put '.github/100% done.yml' '# note'
git -C "${R}" mv .github/workflows/old.yml .github/workflows/new.yml
commit more
run env GITHUB_ACTIONS=true bash "${subject}" base
rc "a comment line in a governing file is still a violation" 1
line "it is reported as well as the list" ".github/100% done.yml:1: comment line"
line "a file under .claude is listed" "  .claude/CLAUDE.md"
line "a moved file is listed under its new name" "  .github/workflows/new.yml"
line "and under its old name" "  .github/workflows/old.yml"
line "the notice separates paths with commas and writes % as %25" "::notice title=Governing files changed::.claude/CLAUDE.md, .github/100%25 done.yml, .github/workflows/ci.yml, .github/workflows/new.yml, .github/workflows/old.yml, .mcp.json"
line ".mcp.json at the top, which adds tools to Claude sessions, is listed" "  .mcp.json"
hasnt "and one in a folder below is not: neither the list nor the notice names it" "sub/.mcp.json"
yes_ "the workflow names the base branch as refs/remotes/origin/<branch>, which a tag or a local branch of the same name cannot shadow" 'grep -q -F -e "check-tree.sh \${BASE_REF:+\"refs/remotes/origin/\${BASE_REF}\"}" "${here}/../workflows/checks.yml"'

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
check
line "a tracked path that no longer exists and an untracked file are skipped" "check-tree: no violations (files checked: 2, exempt: 0, binary: 0)"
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
new
mkdir -p "${R}/module" "${R}/${vendored%/*}"
printf '# note\n' > "${R}/untracked.sh"
ln -s untracked.sh "${R}/to-file.sh"
ln -s 'a note kept in the target of a link' "${R}/dangling"
ln -s untracked.sh "${R}/LICENSE"
ln -s "${pristine}" "${R}/${vendored}"
git -C "${R}" add to-file.sh dangling LICENSE "${vendored}"
git -C "${R}" update-index --add --cacheinfo "160000,$(git -C "${R}" hash-object -t tree /dev/null),module"
check
rc "tracked symbolic links and a submodule fail" 1
for path in to-file.sh dangling LICENSE "${vendored}" module; do
    line "${path}: neither a link, whatever its name and whatever it points to, nor a submodule passes" "${path}: ${not_regular}"
done
lines "each is reported once: the file behind a link is not read, so its comment line is not reported, and a link at the path of an exempt file is not exempt" 5

echo "12. the check checks itself"
new
mkdir -p "${R}/.github/scripts" "${R}/.github/tests"
cp "${subject}" "${R}/.github/scripts/check-tree.sh"
cp "${self}" "${here}/lib.sh" "${here}/check-tree-lib.sh" "${R}/.github/tests/"
git -C "${R}" add .github
check
rc "the script, this test and the two files it reads in pass" 0
line "all four were checked" "check-tree: no violations (files checked: 4, exempt: 0, binary: 0)"

echo "13. the workflows"
flows=${here}/../workflows
OUT=$(cd "${here}" && for name in *.sh; do grep -q -E "^ +run: .*bash \.github/tests/${name//./\\.}\$" "${flows}/checks.yml" || printf '%s ' "${name}"; done 2>&1)
yes_ "a step of checks.yml runs every .sh file directly in .github/tests except the two that the tests read in, so a new test file needs a step there" '[ "${OUT}" = "check-tree-lib.sh lib.sh " ]'
jobs=$(sed -n '/^jobs:$/,$ s/^  \([^ :]*\):.*$/\1/p' "${flows}/checks.yml" | grep -v -x checks | paste -s -d ' ')
yes_ "the job checks waits for every other job of checks.yml, listed on one line as needs: [a, b] in the order of the file: its result stands for all of them, so that a branch rule can require the one name" 'grep -q -x -F -e "    needs: [${jobs// /, }]" "${flows}/checks.yml"'
base=$(sed -n 's/^FROM //p' "${here}/../../${vendored%/*}/Dockerfile" | tail -n 1)
yes_ "the license helper is tested in the image that the last FROM line of the Dockerfile names, so with the Ubuntu, the bash and the coreutils of a user's container" 'grep -q -F -e " ${base} bash .github/tests/unity-license.sh" "${flows}/checks.yml"'
yes_ "checks and build run with if: always(): GitHub counts a skipped job as passed even where a branch rule requires it, so each has to run and fail when a job it waits for did not succeed" 'grep -A2 -x -e "  checks:" "${flows}/checks.yml" | grep -q -x -F -e "    if: always()" && grep -A2 -x -e "  build:" "${flows}/devcontainer-build-and-push-release.yml" | grep -q -x -F -e "    if: always()"'

finish
