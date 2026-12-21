/**
 * Coolify for Webship Workspace: a platform plugin.
 *
 * What the package carries is placed by the installer from the manifest: the builder and the CLI tool in the sites
 * folders, their functions and argparse under core/scripts/plugins/coolify/ (with the first feature of an app),
 * and its AI items (ai/ in this package) in the folder of their kind: the agents in AI Agents, the skill in AI Skills,
 * the command in AI Commands, the prompts in AI Prompts. The dashboard needs nothing drawn for it: the builder is in
 * the Build list because it is a cmd-*-project.sh, the row menus are the core's, the AI items are listed like any
 * other. What register() adds is what the assistant is told.
 *
 * Everything the dashboard is asked for goes through `api`; this package requires nothing from the dashboard's own
 * files, so it can be installed from npm and removed without a trace.
 */

import type { PluginApi } from '@webship.co/workspace-plugin-api';

/**
 * The plugin's name. A Coolify app is a DDEV project of type php (nginx in front of the app, with the app, its database,
 * its queue and its sandboxed server as services): the plugin claims it with .ddev/config.coolify.yaml, and the core's
 * tools call its functions under coolify.
 */
export const PLATFORM = 'coolify';

/** The commands the installer places in every sites folder. */
export const COMMANDS = ['cmd-coolify-project.sh', 'cmd-tools-coolify-cli.sh'];

/** The agents the installer places in the AI Agents folder. */
export const AGENTS = ['coolify-site-builder', 'coolify-tester'];

/** The skill the installer places in the AI Skills folder (a folder each, with its SKILL.md). */
export const SKILLS = ['coolify-scenarios'];

/** The slash command the installer places in the AI Commands folder. */
export const AI_COMMANDS = ['coolify-test'];

/** The prompts the installer places in the AI Prompts folder: each a whole launch command for a new session. */
export const PROMPTS = ['coolify-build-and-test', 'coolify-scenarios-for-an-area'];

/** What the assistant is told about Coolify in this workspace. */
export function assistantContext(): string {
  return [
    'Coolify (a plugin, @webship.co/workspace-coolify): a self-hosted PaaS is built with',
    '`bash cmd-coolify-project.sh <name> --install --add-users` from a sites folder (dev, test, sandboxes, demos):',
    'a DDEV project of type php with no database container of DDEV\'s, whose nginx sends https://<name>.ddev.site to the app (the official coollabsio/coolify image, with its PostgreSQL and Redis),',
    'which manages one server of the project\'s own (the service "server": Docker in Docker with SSH, at a fixed address of the project\'s sandbox network); the host\'s Docker socket is never mounted, the app never gets SSH to the host, and each container is capped at 1 GB.',
    'The app makes the first account at its first start; auto-update is off.',
    '`--install` adds the test content of the step pack @webship-js/coolify-steps (the project Webship with the environments production and staging, the application webship-web from nginx:alpine, the images a deployment uses pulled into the server);',
    '`--add-users` makes the accounts administrator (the first account, owner of Root Team) and member (a member of Root Team), signing in as administrator@example.com and member@example.com with the workspace\'s shared password.',
    '`bash cmd-tools-coolify-cli.sh <name>` says what the app is; `--docker <args>` runs the docker CLI on the project\'s own server, `--artisan <args>` the app\'s console,',
    '`--restart` restarts the project, `--logs` shows the app\'s log,',
    '`--counts` says what the app and its server hold, `--add-users` and `--cancel-users` manage the default accounts.',
    '`bash cmd-tools-testing.sh <name>` sets up webship-js with the Coolify step pack; `--run` runs the suite.',
    `For Coolify work, hand over to the agents ${AGENTS.map((a) => `\`${a}\``).join(' and ')}.`,
    `The plugin also places the skill ${SKILLS.map((a) => `\`${a}\``).join(', ')} (the step pack's phrases, by area) in ai-skills/,`,
    `the command ${AI_COMMANDS.map((a) => `\`/${a} <site>\``).join(', ')} in ai-commands/ and the prompts ${PROMPTS.map((a) => `\`${a}\``).join(' and ')} in ai-prompts/.`,
    'Only the self-hosted app: never a cloud account, a cloud provider\'s token or a sign-in to any vendor service, and never the host as a server.',
  ].join(' ');
}


export function register(api: PluginApi): void {
  api.addAssistantContext(assistantContext);
}
