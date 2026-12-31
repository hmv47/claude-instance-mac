#!/bin/zsh -f
# Tests for claude-instance, in a home folder of their own with a stand-in for
# Claude Code. With REAL_CLAUDE=/path/to/claude also a few with the real one
# (not logged in; nothing is sent to an account).
emulate -R zsh
setopt no_unset typeset_silent
CI=${0:A:h:h}/claude-instance
T=$(mktemp -d "${TMPDIR:-/tmp}/ci-test.XXXXXX"); T=${T:A}
export HOME="$T/home folder" PATH="$T/home folder/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
unset CLAUDE_CONFIG_DIR CLAUDE_CODE_OAUTH_TOKEN
mkdir -p $HOME/.local/bin $HOME/.claude/skills/{mine,synced}
trap 'rm -rf -- "$T"' EXIT
bad=0 n=0
ok() { n=$((n+1)); print -r -- "ok    $1"; }
no() { n=$((n+1)); bad=$((bad+1)); print -r -- "FAIL  $1"; [ -z "${2-}" ] || print -r -- "$2" | sed 's/^/      /'; }
is() { if [ "$2" = "$3" ]; then ok "$1"; else no "$1" "wanted: $3
got:    $2"; fi; }
has() { if [[ $2 == *"$3"* ]]; then ok "$1"; else no "$1" "wanted: $3
got:    $2"; fi; }
hasnt() { if [[ $2 != *"$3"* ]]; then ok "$1"; else no "$1" "not wanted: $3
got:    $2"; fi; }
run() { out=$("$CI" "$@" 2>&1 </dev/null); rc=$?; }

# The stand-in: a login is the file "$T/login-<folder>", so it is tied to the folder like in the Keychain.
cat > $HOME/.local/bin/claude <<'F'
#!/bin/zsh -f
T=${HOME:h}; key="$T/login-${${CLAUDE_CONFIG_DIR:-main}:t}"
case "$1 ${2-}" in
  "auth status") [ -e "$key" ] || { echo "Not logged in"; exit 1; }
    print -l "Organization: Test Org" "Sign-in ends: between 2027-01-02 and 2027-01-04 (about a month)" ;;
  "auth logout") rm -f -- "$key" ;;
  *) print -r -- "dir=${CLAUDE_CONFIG_DIR-} token=${CLAUDE_CODE_OAUTH_TOKEN-none} art=${CLAUDE_CODE_DISABLE_ARTIFACT-} extra=${EXTRA-} args=$*"
    [ "${FAKE_SLEEP-}" = "" ] || sleep "$FAKE_SLEEP"
    [[ ${CLAUDE_CODE_OAUTH_TOKEN-} != *bad* ]] ;;
esac
F
chmod +x $HOME/.local/bin/claude
print '{"hasCompletedOnboarding":true,"oauthAccount":{"x":1},"mcpServers":{"a":{}},"projects":{"/p1":{"hasTrustDialogAccepted":true,"mcpServers":{"b":{}}},"/p2":{}}}' > $HOME/.claude.json
print '# mine' > $HOME/.claude/CLAUDE.md
TOK=sk-ant-oat01-aaaaaaaaaaaaaaaaaaaaaaaaaaaa BAD=sk-ant-oat01-badbadbadbadbadbadbadbad
D="$HOME/.claude-h2"

run; has "help" "$out" "Usage:"
for x in H2 -a a_b "a b" "" ; do run create "$x"; [ $rc -ne 0 ] && ok "bad name '$x' refused" || no "bad name '$x' refused" "$out"; done
run create h2; is "create: exit code" $rc 0; has "create: isolated" "$out" "isolated: no connectors"; hasnt "create: no PATH hint" "$out" ".zshrc"
is "links to ~/.claude" "$(readlink $D/projects) $(readlink $D/CLAUDE.md)" "$HOME/.claude/projects $HOME/.claude/CLAUDE.md"
is "trusted folders only" "$(python3 -I -c 'import json,sys; d=json.load(open(sys.argv[1])); print(sorted(d), d["projects"])' $D/.claude.json)" "['hasCompletedOnboarding', 'projects'] {'/p1': {'allowedTools': [], 'mcpServers': {}, 'hasTrustDialogAccepted': True}}"
is "rights of the folder and files" "$(stat -f %Lp $D $D/instance.env $D/.claude.json | xargs)" "700 600 600"
run create h2; [ $rc -ne 0 ] && ok "create twice refused" || no "create twice refused" "$out"
out=$(CLAUDE_CODE_OAUTH_TOKEN=other claude-h2 a "b  c"); has "launcher: folder, no inherited token, settings, arguments" "$out" "dir=$D token=none art=1 extra= args=--settings $D/instance-settings.json a b  c"
is "skills: own ones only" "$(ls $D/skills)" "mine"
rmdir $HOME/.claude/skills/mine; claude-h2 >/dev/null; is "skills: link to a deleted one removed" "$(ls $D/skills)" ""
print 'EXTRA="one two"' >> $D/instance.env; has "own line in instance.env" "$(claude-h2)" "extra=one two"
run list; is "list: exit code" $rc 0; has "list: not logged in" "$out" "(not logged in)"; has "list: isolated" "$out" "isolated"; hasnt "list: no warning" "$out" "warning"
run edit h2 --isolate off; has "isolate off" "$(claude-h2)" "art= extra=one two args="
run edit h2 --isolate on; run list; has "isolate on again" "$out" "isolated"

out=$(print -r -- $TOK | "$CI" edit h2 --token 2>&1); has "token: checked and stored" "$out" "Token works."
is "token: rights" "$(stat -f %Lp $D/oauth-token)" 600; has "token: used" "$(claude-h2)" "token=$TOK"
out=$(print -r -- $BAD | "$CI" edit h2 --token 2>&1); has "token: a bad one is refused" "$out" "didn't work"; has "token: the old one stays" "$(claude-h2)" "token=$TOK"
out=$(print -r -- "hello" | "$CI" edit h2 --token 2>&1); has "token: something else is refused" "$out" "doesn't look like"
run list; has "token: added today" "$out" "setup-token (added $(date +%F))"; has "token: ends in a year" "$out" "about $(date -v+365d +%F)"
run edit h2 --rename h3; is "rename with a token: exit code" $rc 0; has "rename: the token moves along" "$(claude-h3)" "dir=$HOME/.claude-h3 token=$TOK"
[ ! -e $HOME/.local/bin/claude-h2 ] && ok "rename: old command gone" || no "rename: old command gone"
run edit h3 --rename h2; run edit h2 --no-token; has "token removed" "$out" "no account now"

touch "$T/login-.claude-h2"; run list; has "login: end" "$out" "2027-01-02 to 2027-01-04"
run edit h2 --rename h4; [ $rc -ne 0 ] && [ -d $D ] && ok "rename with a login asks first" || no "rename with a login asks first" "$out"
run edit h2 --rename h4 -y; has "rename -y: says to log in again" "$out" "claude-h4 auth login"; [ ! -e "$T/login-.claude-h2" ] && ok "rename -y: old login removed" || no "rename -y: old login removed"
touch "$T/login-.claude-h4"; print '{}' > $HOME/.claude-h4/.credentials.json; run edit h4 --rename h2; is "rename: a login in a file is no reason to ask" $rc 0; rm -f $D/.credentials.json "$T/login-.claude-h4"

FAKE_SLEEP=20 claude-h2 >/dev/null & pid=$!; sleep 1
run delete h2 -y; has "delete: refused while in use, with the right PID" "$out" "in use (PID $pid"
run edit h2 --rename h5; has "rename: refused while in use" "$out" "in use"
pkill -P $pid; kill $pid 2>/dev/null; wait $pid 2>/dev/null; sleep 1
run delete h2; has "delete: needs -y without a terminal" "$out" "pass -y"
print keep > $HOME/.claude/projects/keep; touch "$T/login-.claude-h2"
run delete h2 -y; is "delete: exit code" $rc 0; [ ! -e $D ] && [ ! -e "$T/login-.claude-h2" ] && [ ! -e $HOME/.local/bin/claude-h2 ] && ok "delete: folder, login and command gone" || no "delete: folder, login and command gone" "$out"
is "delete: shared history stays" "$(cat $HOME/.claude/projects/keep)" keep
out=$(print -r -- $BAD | "$CI" create h9 --token 2>&1); [ ! -e $HOME/.claude-h9 ] && [ ! -e $HOME/.local/bin/claude-h9 ] && ok "failed create leaves nothing" || no "failed create leaves nothing" "$out"
out=$(PATH=/usr/bin:/bin:/usr/sbin:/sbin "$CI" create h6 2>&1); has "hint if ~/.local/bin is not in PATH" "$out" 'export PATH="$HOME/.local/bin:$PATH"'
mkdir $T/brew; mv $HOME/.local/bin/claude $T/brew/claude; out=$(PATH="$PATH:$T/brew" claude-h6 x); has "Claude Code from another folder in PATH (Homebrew)" "$out" "args=--settings"
run list; has "no Claude Code: clear message" "$out" "Claude Code not found"; mv $T/brew/claude $HOME/.local/bin/claude

if [ -n "${REAL_CLAUDE-}" ]; then
  rm -f $HOME/.local/bin/claude; ln -s "${REAL_CLAUDE:A}" $HOME/.local/bin/claude
  print -r -- "-- real Claude Code: $(claude --version)"
  run create r1; is "real: create" $rc 0
  run list; has "real: list" "$out" "(not logged in)"
  ( sleep 25 | script -q /dev/null claude-r1 >/dev/null 2>&1 ) & sleep 8
  p=$(pgrep -f "instance-settings.json" | head -1); print "      PID $p, environment visible: $(/bin/ps -wwE -o command= -p ${p:-1} | grep -c 'CLAUDE_CONFIG_DIR=')"
  run delete r1 -y; has "real: a running session is noticed" "$out" "in use"
  pkill -f "instance-settings.json"; sleep 2
  run delete r1 -y; is "real: delete" $rc 0
fi
print; print "$n checks, $bad failed"; [ $bad -eq 0 ]
