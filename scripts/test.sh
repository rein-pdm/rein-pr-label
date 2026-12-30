#!/usr/bin/env bash
# Offline test: label-pr.sh with a stub gh, then the walks of the program.
here=$(cd "$(dirname "$0")" && pwd)
tmp=$(mktemp -d) || exit 1
trap 'rm -rf "$tmp"' EXIT
fail=0
cat > "$tmp/gh" <<'STUB'
#!/usr/bin/env bash
# Serves $PR and $REPO through the caller's --jq, knows the labels in $HAVE,
# and logs each write.
path=$2
case "$*" in *" -f "*) echo "${*:2}" >> "$LOG"; exit 0 ;; esac
case $path in
  */pulls/*) [ -n "$PR" ] || exit 1; jq -r "$4" <<<"$PR" ;;
  */labels/*)
    case " $HAVE " in *" ${path##*/} "*) exit 0 ;; esac
    echo "gh: ${LABEL_ERROR:-Not Found (HTTP 404)}" >&2; exit 1 ;;
  *) jq -r "$4" <<<"$REPO" ;;
esac
STUB
chmod +x "$tmp/gh"
export LOG="$tmp/log" HAVE="bug enhancement documentation" PR REPO LABEL_ERROR=
admin='{"permissions":{"admin":true,"push":true,"triage":true}}'
write='{"permissions":{"admin":false,"push":true,"triage":true}}'
read_only='{"permissions":{"admin":false,"push":false,"triage":false}}'

pr() { jq -nc --arg t "$1" --arg l "${2-}" --arg s "${3-open}" \
  '{state:$s,title:$t,labels:($l|split(",")|map({name:.}))}'; }

# check <name> <mode> <want word> <want writes>
check() {
  : > "$LOG"
  got=$(PATH="$tmp:$PATH" bash "$here/label-pr.sh" "o/r#7" $2 2>/dev/null) || got="exit"
  writes=$(paste -sd';' "$LOG")
  if [ "$got" != "$3" ] || [ "$writes" != "$4" ]; then
    echo "FAIL $1: got [$got] [$writes], want [$3] [$4]"
    fail=1
  fi
}
add() { echo "repos/o/r/issues/7/labels -f labels[]=$1"; }
new="repos/o/r/labels -f name=maintenance -f color=c5def5"

REPO=$admin
PR=$(pr 'fix(x): y');            check "fix" "" labelled "$(add bug)"
PR=$(pr 'Feat!: y');             check "feat" "" labelled "$(add enhancement)"
PR=$(pr 'docs: y');              check "docs" - labelled "$(add documentation)"
PR=$(pr 'chore: y');             check "new label" "" labelled "$new;$(add maintenance)"
                                 check "check writes nothing" check missing ""
PR=$(pr 'Fix the $(id) thing');  check "no kind" "" unclear ""
                                 check "no kind, check" check missing ""
                                 check "judged" bug labelled "$(add bug)"
                                 check "bad kind" wip exit ""
PR=$(pr 'Map: four views');      check "unknown type" "" unclear ""
PR=$(pr 'fix: y' 'wip');         check "other label" "" labelled "$(add bug)"
PR=$(pr 'fix: y' 'x,Enhancement'); check "kind kept" "" labelled ""
PR=$(pr 'x' 'dependencies');     check "dependabot" check labelled ""
PR=$(pr 'fix: y' '' closed);     check "closed" "" skipped ""
PR=;                             check "API failure" "" exit ""
PR=$(pr 'chore: y')
LABEL_ERROR='HTTP 502';          check "label read failure" "" exit ""
LABEL_ERROR=
REPO=$write;                     check "no admin, no label" "" skipped ""
                                 check "no admin, check" check skipped ""
PR=$(pr 'fix: y');               check "no admin, has label" "" labelled "$(add bug)"
REPO=$read_only;                 check "read only" "" skipped ""
PATH="$tmp:$PATH" bash "$here/label-pr.sh" 'o/r#7;id' >/dev/null 2>&1 &&
  { echo "FAIL bad ref accepted"; fail=1; }

# A failure names its cause, the next step and a run code on stderr.
PR=$(pr 'chore: y')
REPO=$admin
LABEL_ERROR='HTTP 502'
err=$(PATH="$tmp:$PATH" bash "$here/label-pr.sh" 'o/r#7' 2>&1 >/dev/null)
LABEL_ERROR=
case $err in
  *'HTTP 502'*'of o/r#7. See the gh error above'*'Run code: '[0-9]*) ;;
  *) echo "FAIL failure text: $err"; fail=1 ;;
esac

# says <name> <want stderr text> <label-pr.sh arguments...>
says() {
  name=$1 want=$2; shift 2
  err=$(PATH="$tmp:$PATH" bash "$here/label-pr.sh" "$@" 2>&1 >/dev/null)
  case $err in *"$want"*) ;; *) echo "FAIL $name: $err"; fail=1 ;; esac
}
says "bad link names itself" "'nope' is not a pull request link" nope
says "bad kind names itself" "'wip' is not a kind" o/r#7 wip
REPO=$write; says "skip: no label" "o/r has no label maintenance" o/r#7
REPO=$read_only; says "skip: no rights" "may not label in o/r" o/r#7
PR=$(pr 'fix: y' '' closed); says "skip: closed" "it is closed" o/r#7

# walk <name> <want text> <answers...>
walk() {
  name=$1 want=$2; shift 2
  out=$(cd "$here/.." && rein step --root . --entry main --json \
    --input pr=o/r#7 "$@" 2>&1)
  case $out in *"$want"*) ;; *) echo "FAIL walk $name: $out"; fail=1 ;; esac
}
walk "labelled" '"instruction":"labelled","kind":"done"' --answer 'main.result={"word":"labelled"}'
walk "skipped" '"instruction":"skipped","kind":"done"' --answer 'main.result={"word":"skipped"}'
walk "failed" '"instruction":"failed","kind":"done"' --answer 'main.result={"word":"failed"}'
walk "judged" 'label-pr.sh\" \"o/r#7\" \"bug\"' --answer 'main.result={"word":"unclear"}' \
  --answer judge_kind.kind=bug
walk "judged, failed" '"instruction":"failed","kind":"done"' \
  --answer 'main.result={"word":"unclear"}' --answer judge_kind.kind=bug \
  --answer 'judge_kind.result={"word":"failed"}'
walk "judged, still unclear" 'invalid value `unclear`' \
  --answer 'main.result={"word":"unclear"}' --answer judge_kind.kind=bug \
  --answer 'judge_kind.result={"word":"unclear"}'
# The README installs this version from this repository, not an old release.
pin=$(jq -r '"\(.repository | sub(":"; ".com/")).git#v\(.version)\""' "$here/../package.json")
grep -qF "$pin" "$here/../README.md" ||
  { echo "FAIL README does not install $pin"; fail=1; }

[ "$fail" -eq 0 ] && echo "ok: pr-label tests passed"
exit "$fail"
