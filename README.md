# @webship.co/workspace-coolify

<!-- links:start -->
**Links:** [npm](https://www.npmjs.com/package/@webship.co/workspace-coolify) · [GitHub](https://github.com/webship/workspace-coolify) · [Issues](https://github.com/webship/workspace-coolify/issues) · [Releases](https://github.com/webship/workspace-coolify/releases) · [Webship Workspace](https://webship.co/docs/webship-workspace/1.0.x)
<!-- links:end -->

<p align="center"><img src="https://raw.githubusercontent.com/webship/coolify-steps/2.0.x/assets/logo.svg" alt="Coolify logo" width="120"></p>

Coolify for the [Webship Workspace](https://github.com/webship/workspace) dashboard: a builder that makes a real
Coolify self-hosted PaaS in containers (its official image with its PostgreSQL and Redis, managing a sandboxed server
of the project's own: Docker in Docker with SSH, never the machine's socket and never SSH to the machine), the test
content of the step pack, a tool that runs the docker CLI on that server, the app's console, a restart, the log and
the accounts, the default accounts in their roles, the
[Coolify step pack](https://github.com/webship/coolify-steps) wired into the workspace's testing setup, and
its AI items (two agents, a skill, a command and two prompts), each listed in the workspace folder of its kind.

The workspace is container-based (DDEV by default): an app is a row like any other, so the row menus the core draws
(start, stop, launch, clone, remove, tests) work on it unchanged. The plugin claims its apps with a file of its own
(`.ddev/config.coolify.yaml`), so the Tests menu of the row offers the plugin's test users (see
[The default accounts](#the-default-accounts)).

It is made from the reference platform plugin, `@webship.co/workspace-wordpress`.

## Install

```bash
cd ~/workspace
bash core/scripts/plugins.sh --require @webship.co/workspace-coolify --with-needs   # npm install into the dashboard
bash core/scripts/plugins.sh --activate coolify --with-needs                        # plugins.coolify in settings.yml
bash core/scripts/plugins.sh --install coolify                                      # commands, functions, args, AI items
bash core/scripts/plugins.sh --configure coolify                                    # nothing to configure: it has no settings file
```

Or the same steps with the core's command line, from the workspace: `webship-workspace plugin require coolify --with-needs`, then `plugin activate`, `plugin install` (and `plugin configure`) with the same name.

The same four steps are buttons on the dashboard's **Settings → Plugins** page. `--install` is idempotent.
`--uninstall` removes what it placed; an AI item you edited stays. `--remove coolify` then takes the package out of
the dashboard.

Everything the plugin carries lands in the folder it belongs to, when that folder is an active workspace folder:

| What | Lands in |
| --- | --- |
| `cmd-coolify-project.sh`, `cmd-tools-coolify-cli.sh` | every active sites folder: `dev/`, `test/`, `sandboxes/`, `demos/` |
| The agents `coolify-site-builder`, `coolify-tester` | `ai-agents/` |
| The skill `coolify-scenarios` | `ai-skills/` |
| The command `/coolify-test` | `ai-commands/` |
| The prompts `coolify-build-and-test`, `coolify-scenarios-for-an-area` | `ai-prompts/` |

There they are listed like any other item of the folder, and installed into Claude Code from there.

## What it needs

A workspace starts empty, so the manifest says what else this plugin needs (`needs`):

- one sites folder, for the builder and the tool: `dev`, `test`, `sandboxes`, `demos` (`dev` is the one added when none is there). The folder also carries `cmd-tools-testing.sh` and the Users tools this plugin's hooks answer to.
- `ai-agents`, `ai-skills`, `ai-commands` and `ai-prompts`: the AI folders its agents, its skill, its command and its prompts are placed in.

`--require` says so, `--activate` and `--install` stop until the workspace has them, and `--with-needs` adds what is missing first:

```bash
bash core/scripts/plugins.sh --activate coolify --with-needs   # dev and the four AI folders are required, activated and installed first
bash core/scripts/plugins.sh --install coolify
```

Everything the builder runs for an app runs in containers, through the container tool the workspace already needs:
the app, its database, its queue and its server are services of the project, and every script the builder runs in
the app is read from its input in the app's container. The plugin asks for no command of its own on the machine. Its
apps run on DDEV, the workspace's default runtime; the builder does not offer the other runtimes of the workspace
yet.

An app is five containers, each capped at 1 GB: the web container (nginx in front of the app), `coolify` (the app,
about 450 MB), `postgres` (about 45 MB), `redis` (about 10 MB) and `server` (Docker in Docker with SSH, about 200 MB
with a deployed application). The server needs a privileged container, as Docker in Docker always does; nothing is
published on the machine.

## The server is the project's own

The app manages one server, `localhost`: the `server` service of the project, at a fixed address (`.10`) of the
project's own `sandbox` network (a `/24` range made from the project's name). The app reaches every server over SSH;
the server's first start makes the app's key pair in a volume they share and lets the public key in for root (a key
only, never a password). The name the app gives its first server, `host.docker.internal`, is mapped to that address
in the app's container, ahead of the machine's own entry the container tool adds; the builder checks the mapping,
stops the project if it is wrong, and then sets the server's address in the app. **The machine's Docker socket is
never mounted and the app never gets SSH to the machine**, so a deployment can never touch a container of the
machine. The server's data and the app's data are volumes of the project, removed with it.

## What the package holds

| Path | What it is |
| --- | --- |
| `commands/cmd-coolify-project.sh` | The builder, in the Build list as **Coolify (a self-hosted PaaS, with a sandboxed server of its own)**, installed into every sites folder |
| `commands/cmd-tools-coolify-cli.sh` | The run of an app: what it is, the docker CLI on its server, its console, a restart, its log, what it holds, the default accounts |
| `scripts/functions/fun-coolify.sh` | The bash functions behind both, sourced by bootstrap once installed; the names the core's tools look for (`set_coolify_users`, `add_coolify_users`, `cancel_coolify_users`, `testing_configure_coolify`) |
| `scripts/args/arg-coolify.sh`, `arg-coolify-cli.sh` | Their argparse; the Build form draws the builder's flags from the first |
| `testing/site.feature` | The first feature an app gets when testing is set up |
| `ai/agents/coolify-site-builder.md` | The agent that builds and maintains apps with these commands |
| `ai/agents/coolify-tester.md` | The agent that writes and runs scenarios with the step pack |
| `ai/skills/coolify-scenarios/` | The skill: the step pack's phrases by area, the traps found on a real app, four example features |
| `ai/commands/coolify-test.md` | The slash command `/coolify-test <site>`: set up, match every step, run, report |
| `ai/prompts/coolify-build-and-test.md`, `coolify-scenarios-for-an-area.md` | Two prompts: whole launch commands for a new session |
| `src/index.ts` | `register(api)`: what the assistant is told about Coolify here |
| `features/coolify.feature` | Scenarios for the dashboard's own browser suite |

The `workspacePlugin` block in `package.json` is the manifest the installer reads.

## What is different from a CMS

| | WordPress (the reference) | Coolify |
| --- | --- | --- |
| Project | `--project-type=wordpress` | `--project-type=php --webserver-type=nginx-fpm`, no database container of DDEV's; nginx sends every request to the app |
| Recognised by | The DDEV project type | The file `.ddev/config.coolify.yaml`, the plugin's claim on the project (it tells the web container where the app answers) |
| Getting the code | `wp core download` | The official image `coollabsio/coolify` (4.7.13), `postgres:15-alpine`, `redis:7-alpine` and `docker:29.10.2-dind` for the server (`COOLIFY_VERSION`, `COOLIFY_ENGINE_VERSION`, `COOLIFY_DB_IMAGE`, `COOLIFY_REDIS_IMAGE` change them) |
| Install | `wp core install` | The app migrates and seeds itself at its first start, and makes the first account from its `ROOT_USER_*` settings; its passwords and keys are made once into `.ddev/.env.coolify` (only its owner reads it); auto-update off |
| Database | MariaDB | PostgreSQL and Redis, services of the project |
| Accounts | WP-CLI | A script the app runs, read from its input (never on a command line) |
| Removing it | `ddev delete` | The same; the server's and the app's volumes go with it |
| Tests menu of the row | Reads the project type | The plugin's claim: the core offers the plugin's test users (`coolify`) |

No public domain and no account anywhere: the app answers at `https://<name>.ddev.site` through the container tool's
router. Coolify is under the Apache-2.0 licence; only the self-hosted app is used, with no cloud account and no
cloud provider's token.

## Users and roles

| User | Email (what the sign-in page asks for) | Role | What they can do |
| --- | --- | --- | --- |
| `administrator` | `administrator@example.com` | The first account: owner of `Root Team`, the instance's administrator | Everything |
| `member` | `member@example.com` | Member of `Root Team` | See the team's projects, servers and resources; no settings, no deletion |

## The commands

Run them from a sites folder. `--help` is safe on both.

### Build an app

```bash
cd ~/workspace/dev
bash cmd-coolify-project.sh coolifysite --install --add-users   # the test content and the accounts
bash cmd-coolify-project.sh coolifybare                         # the app and its first server, the first account only
```

| Flag | What it does |
| --- | --- |
| `--install` | The test content of the step pack: the project `Webship` with the environments `production` and `staging`, the application `webship-web` (image `nginx:alpine`, made, not deployed), the onboarding done, and the app's helper image and `nginx:alpine` pulled into the server |
| `--add-users` | The accounts administrator and member, both in `Root Team`, which each opens at sign-in |
| `--launch` | Open the app when it is ready |

The app answers at `https://coolifysite.ddev.site`. A project of the same name is deleted first. The first build
pulls the four images (about 650 MB) and builds the server's image; a build after that takes about two minutes.

### Work on an app

```bash
bash cmd-tools-coolify-cli.sh coolifysite                       # release, server, what it holds
bash cmd-tools-coolify-cli.sh coolifysite --docker "ps -a"      # the docker CLI on the project's own server
bash cmd-tools-coolify-cli.sh coolifysite --artisan "about"     # the app's own console
bash cmd-tools-coolify-cli.sh coolifysite --restart             # the project's containers restarted
bash cmd-tools-coolify-cli.sh coolifysite --logs                # the end of the app's log
bash cmd-tools-coolify-cli.sh coolifysite --counts              # accounts, teams, projects, environments, applications, the server's containers and images
bash cmd-tools-coolify-cli.sh coolifysite --add-users           # the default accounts again
bash cmd-tools-coolify-cli.sh coolifysite --cancel-users        # remove them (the first account stays)
```

A value of `--docker` that starts with a dash is joined to the flag with `=`, or the tool takes it for an option of
its own.

### The default accounts

| Account | Email (what the sign-in page asks for) | Role | Handle in the tests |
| --- | --- | --- | --- |
| `administrator` | administrator@example.com | Owner of `Root Team`, the instance's administrator | `administrator` |
| `member` | member@example.com | Member of `Root Team` | `member` |

Each account has the password of the workspace's other default lists (the app asks for 8 characters with upper and
lower case, a number and a symbol). They are written by a script the app reads from its input. **Cancel** removes the
member; the first account stays, as the app needs one. They are for local apps and for tests.

The row's Tests menu offers **Add the test users** and **Cancel the test users** for an app this plugin claims: they
run the same list as

```bash
bash cmd-tools-add-users.sh coolifysite coolify       # the core's tool, with the plugin's list
bash cmd-tools-cancel-users.sh coolifysite coolify
```

### Test an app

```bash
bash cmd-tools-testing.sh coolifysite                  # webship-js, the step pack, the users registry, a first feature
bash cmd-tools-testing.sh coolifysite --run            # run the suite in the container
bash cmd-tools-testing.sh coolifysite --run --path tests/features/site.feature
```

`cmd-tools-testing.sh` is the workspace's own. For a Coolify app it also adds `@webship-js/coolify-steps` to
`package.json`, lists its step definitions in `cucumber.js` after webship-js's own, writes the users registry (the
handles above with the email the sign-in page asks for and the name the account menu shows, overridable with
`WEBSHIP_USER_<HANDLE>_USERNAME` and `_PASSWORD`), the pack's settings (`paas`), the tags that keep the pack's
assertions that must fail and its first-run feature out of a normal run, the browser noise of a deployment to leave
out, and the app's address in place of the starter's `http://localhost:8080`. It places `tests/features/site.feature`
when the project has none. Run it again and it adds what is missing and keeps what you changed.

A scenario of your own reads like this one, from the step pack's phrases (the skill `coolify-scenarios` lists them by
area):

```gherkin
Feature: Deploy from an image
  Scenario: An application deployed on the project's own server, then removed
    Given I am logged in as "administrator"
    And there is no resource "webship-test-app" in the environment "production" of the project "Webship"
    When I add a resource to the environment "production" of the project "Webship"
    And I choose the "Docker Image" card
    And I fill in "Image name" with "nginx"
    And I fill in "Tag" with "alpine"
    And I press "Create application"
    And I fill in "Name" with "webship-test-app"
    And I save the changes
    And I deploy the resource
    Then the deployment should succeed within 3 minutes
    And the resource status should be "Running"
    When I delete the resource
    Then the page should not list "webship-test-app"
```

`tests/features/site.feature` and the features of the step pack pass on an app built with `--install --add-users`.

## The AI items

`ai/` in the package holds one folder per kind, the manifest's `ai` block names each item, and `--install` places
it in the workspace folder of that kind.

| Kind | Item | Use it to |
| --- | --- | --- |
| Agent | `coolify-site-builder` | Build, maintain or remove an app with the commands above, in containers only |
| Agent | `coolify-tester` | Set the testing stack up, look at the dashboard in the Playwright MCP browser first, write scenarios from the pack's steps and run them; it never creates an account in a suite and never writes a platform name into a step phrase |
| Skill | `coolify-scenarios` | Write a scenario from phrases that exist: the pack's steps by area, the handles of the users registry, the traps found on a real app, and four features that pass on an app with the test content and the default accounts |
| Command | `/coolify-test <site> [feature or @tag]` | Run the suite of an app from inside a session: set up when missing, match every step, run, report what failed and why |
| Prompt | `coolify-build-and-test` | Start a session that builds an app, says what it is, sets the testing stack up and runs the first feature |
| Prompt | `coolify-scenarios-for-an-area` | Start a session that writes and runs the scenarios of one area of an app |

After `--install` each is in its folder on the dashboard. **Install** there puts an agent, a skill or a command
into Claude Code (`~/.claude/agents`, `~/.claude/skills`, `~/.claude/commands`), or from the command line:

```bash
cd ~/workspace/ai-agents   && bash cmd-tools-ai-items.sh coolify-tester --install
cd ~/workspace/ai-skills   && bash cmd-tools-ai-items.sh coolify-scenarios --install
cd ~/workspace/ai-commands && bash cmd-tools-ai-items.sh coolify-test --install
```

A prompt is not installed: it is the whole `claude …` launch command of a new session, and the dashboard's
**New screen** form lists it as a template. By hand, fill the placeholders in and run the command of the file from
the folder it names.

The items are written for any AI CLI, with Claude Code as the default shape: the frontmatter and the file layout
are Claude Code's, the body of each item is plain Markdown that names no tool or feature of one CLI, a command says
in words what its arguments are, and the text between the triple quotes of a prompt can be given to another AI CLI
as it is.

Every step phrase the items show is checked against the definitions of the step pack and of webship-js
(`tests/fixtures/step-definitions.txt`), and every command and flag against the plugin's own.

## Develop it

```bash
npm install     # builds dist/ (TypeScript)
npm run lint
npm test        # the manifest, the commands, the AI items, the functions against a scaffolded project
```

CI runs the same on Node.js 24 and 26, parses every shell script, and runs the plugin's `features/coolify.feature`
against a dashboard with this plugin installed (`webship/workspace/.github/workflows/plugin-browser-suite.yml`).

## Languages

The strings this plugin draws are in `i18n/en.json`, written from the sources by the core's extractor, and translated in `i18n/ar.json`, which the manifest's `translations` ships. On a dashboard drawn in Arabic the plugin's menus, pages and settings labels are in Arabic; an older dashboard shows the English text.

After changing a text a person reads, run `WORKSPACE_APP=<core>/core/workspace-app npm run i18n` and add its translation to each catalog: `npm test` fails on a string that is not in the catalogs.

## Sponsor

Webship-js, its step packs, Webship Workspace and its plugins are free and open source. If they help your team, please [sponsor Webship](https://webship.co/sponsor). Sponsorship keeps them working with every new release of the platforms they test.
