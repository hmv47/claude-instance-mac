# claude-instance for macOS

Run several Claude Code accounts side by side, for example a personal account
and one or more Team accounts. All of them share one conversation history. You
can switch accounts when you hit a usage limit and carry on in the same
conversation, without logging in again.

An instance's account can be a long-lived token from `claude setup-token`
(about a year, model use only) or a normal `auth login`.

Every extra instance is **isolated from claude.ai** by default. It gets no
claude.ai connectors, artifacts, synced skills or plugins, cloud scheduled
tasks, design sync, Claude in Chrome or Remote Control. The only MCP servers it
loads are ones you add yourself.

This is the macOS version, a zsh script. It only uses what macOS brings along,
plus python3 from Apple's command line tools.

## Install

You need [Claude Code](https://code.claude.com/docs/en/setup) (the native
install in `~/.local/bin`, or any `claude` in your `PATH`, such as Homebrew's)
and Apple's command line tools (`xcode-select --install`).

```sh
git clone https://github.com/hmv47/claude-instance-mac.git ~/claude-instance-mac
ln -s ~/claude-instance-mac/claude-instance ~/claude-instance
```

The commands it makes go to `~/.local/bin`. If that isn't in your `PATH` yet,
add this line to `~/.zshrc` and open a new Terminal window:

```sh
export PATH="$HOME/.local/bin:$PATH"
```

## Usage

```sh
~/claude-instance create h2 --token    # makes ~/.claude-h2 and claude-h2; paste a setup-token
claude-h2 --continue                   # carry on with the latest conversation here

~/claude-instance create h5            # or: no token, and log in normally
claude-h5 auth login

~/claude-instance list                 # instances, account, sign-in end, isolation
~/claude-instance edit h2 --token      # replace the token (or --no-token to remove it)
~/claude-instance edit h2 --rename work
~/claude-instance edit h2 --isolate off  # or on; --relink repairs shared links
~/claude-instance edit h2              # no option: open its env file in $EDITOR
~/claude-instance delete h2            # logs out, removes folder (and token) and command
```

`create NAME --allow-claudeai` makes an instance without isolation.

Instance names use lowercase letters, digits and dashes.

## How it works

An instance `NAME` is a config folder `~/.claude-NAME`, used through
`CLAUDE_CONFIG_DIR`. It has its own account (a token in `oauth-token`, or a
login in the macOS Keychain) and its own `.claude.json`.

- **Shared with `~/.claude` through symlinks:** `projects` (conversations and
  memory), `file-history`, `tasks`, `plans`, `agents`, `commands`,
  `output-styles`, `CLAUDE.md`, `settings.json`, `history.jsonl` and
  `keybindings.json` (if it exists).
- **Skills:** each time an instance starts, its launcher links your own skills
  from `~/.claude/skills` into it. The `synced` folder, which holds the skills
  claude.ai syncs to your main account, is never linked.
- **First run:** a new instance starts with onboarding marked done, and it
  trusts the folders your main instance trusts. Nothing else is copied, such
  as MCP servers or account data.
- **Launcher:** `claude-NAME` is a small script in `~/.local/bin`. It sets
  `CLAUDE_CONFIG_DIR`, exports `~/.claude-NAME/instance.env`, and passes
  `~/.claude-NAME/instance-settings.json` with `--settings`. If `instance.env`
  is missing, it refuses to start, so a broken instance never runs unisolated.

The main `claude` (`~/.claude`, `~/.claude.json`) is never changed, except that
`create` adds any missing shared folders to it.

## Accounts: setup-token or login

**Token:** run `claude setup-token` while the browser is signed in to claude.ai
as the account you want. The token it prints is valid for about a year and is
scoped for model use only (`user:inference`). Without the other scopes, nothing
else from claude.ai can load: no connectors, sync, Chrome or Remote Control.
Isolation stays on as a second layer.

- **Paste it** into `create NAME --token` or `edit NAME --token`. It's read
  from the terminal with input hidden, or from stdin, and never from the
  command line.
- **Check:** the script checks it with one tiny Haiku request, and only keeps
  it if the request works. `--no-verify` skips the check.
- **Storage:** it's kept in `~/.claude-NAME/oauth-token` (mode 600). The
  launcher exports it as `CLAUDE_CODE_OAUTH_TOKEN`, which takes priority over a
  stored login.
- **Inherited tokens:** the launcher drops any `CLAUDE_CODE_OAUTH_TOKEN`
  inherited from another instance's shell, so `claude-h5` started from inside
  `claude-h2` never uses h2's token.
- **Expiry:** a token can't report its account or expiry. `list` shows when it
  was added and estimates the end as a year later.
- **Deleting:** `delete` removes the token from this machine but doesn't revoke
  it, so it stays valid until it expires.

**Login:** `claude-NAME auth login` works as usual. That login ends after about
a month, at a fixed date.

Claude Code keeps a login in the macOS Keychain, with
[one entry per config folder](https://code.claude.com/docs/en/authentication#credential-management).
So:

- **Renaming** an instance ends its login, because the folder gets a new name.
  The script asks first, logs out, and tells you to log in again. A token moves
  along.
- **Deleting:** use `delete`, not `rm`. It logs out, which removes the Keychain
  entry.
- **Over SSH** the Keychain is usually locked. Claude Code then keeps the login
  in `~/.claude-NAME/.credentials.json` instead.

## Isolation

Connectors, artifacts and Chrome are blocked twice, in the environment and in
the settings, so one layer still holds if the other is overridden.

| Blocks | Environment (`instance.env`) | Settings (`instance-settings.json`) |
|---|---|---|
| claude.ai connectors (Gmail, Atlassian, Docs, …) | `ENABLE_CLAUDEAI_MCP_SERVERS=false` | `"disableClaudeAiConnectors": true` |
| claude.ai artifacts tools | `CLAUDE_CODE_DISABLE_ARTIFACT=1` | `"enableArtifact": false` |
| Claude in Chrome | `CLAUDE_CODE_ENABLE_CFC=0` | |
| Skills synced from the claude.ai account | | `"syncClaudeAiSkills": false` |
| Plugins the claude.ai org provides, and their MCP servers | | `"syncClaudeAiPlugins": false` |
| Remote Control | | `"disableRemoteControl": true` |
| Cloud scheduled tasks (they run with the account's connectors) | | `permissions.deny: RemoteTrigger` |
| Design projects in the claude.ai org | | `permissions.deny: DesignSync` |

`edit --isolate on|off` adds or removes only these entries. Anything else you
put in either file is kept.

The isolation was tested with the Linux version of this script, on Claude Code
2.1.347: the connector block removes all claude.ai connectors, MCP servers you
add with `claude-NAME mcp add` still load, and the deny rules remove the
RemoteTrigger and DesignSync tools. The settings are the same here, but they
haven't been checked on a logged-in Mac yet. The two sync switches haven't been
checked on either system. Look with `claude-NAME mcp list` and
`claude-NAME plugin list`, and in `~/.claude-NAME/skills`.

Not covered:
- **Managed settings:** a Team or Enterprise org can push managed settings from
  the server, and they override everything here.
- **Account-level tools that stay:** web search, push notifications to your
  phone, and messaging your other Claude sessions.

## Caveats

- **Simultaneous use:** don't open the same conversation in two instances at
  once, because both write to it.
- **Login lifetime:** a login lasts a fixed time, and using it doesn't extend
  it. `list` shows when each one ends. Run `claude-NAME auth login` again when
  it does.
- **Token visibility:** in a token instance, every command Claude runs can see
  `CLAUDE_CODE_OAUTH_TOKEN` in its environment. Plain `claude` started from
  inside one inherits the token too, and runs on that account.
- **Main instance:** never run `claude` with `CLAUDE_CONFIG_DIR=$HOME/.claude`
  set explicitly. It creates a stray `~/.claude/.claude.json`.
- **In-use instances:** `rename` and `delete` refuse while a process is using
  the instance.

## Tests

`test/run.sh` runs in a temporary home folder with a stand-in for Claude Code,
so it doesn't touch your own setup. GitHub Actions runs it on macOS 15 (Intel
and Apple silicon) and 26, and also with the real Claude Code, not logged in. Logging in, the Keychain
and real tokens aren't covered by the tests.
