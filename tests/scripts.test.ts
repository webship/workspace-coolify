import test from 'node:test';
import assert from 'node:assert';
import fs from 'fs';
import os from 'os';
import path from 'path';
import { spawnSync } from 'child_process';

// Compiled, these tests run from dist/tests, so the package root is one folder further up.
const PKG = fs.existsSync(path.join(__dirname, '..', 'package.json')) ? path.join(__dirname, '..') : path.join(__dirname, '..', '..');
const FUNCTIONS = path.join(PKG, 'scripts', 'functions', 'fun-coolify.sh');

// The cucumber.js webship-js scaffolds, as far as the testing hook reads it.
const SCAFFOLD = `module.exports = {
  default: {
    requireModule: ['tsx/cjs'],
    require: [
      'node_modules/webship-js/tests/step-definitions/**/*.js',          // Webship-js core step definitions.
      'tests/step-definitions/**/*.js',                                  // Your custom step definitions.
    ],
    paths: ['tests/features/**/*.feature'],
    worldParameters: {
      launchUrl: process.env.LAUNCH_URL || 'http://localhost:8080',
    },
  },
};
`;

/**
 * A project folder with the testing stack scaffolded, and the tooling folder the installer would have filled. An app
 * of this plugin has the builder's .ddev/config.coolify.yaml.
 */
function project(kind: 'coolify' | 'drupal') {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'coolify-plugin-'));
  const dir = path.join(root, 'dev', 'site1');
  fs.mkdirSync(path.join(dir, '.ddev'), { recursive: true });
  fs.writeFileSync(path.join(dir, '.ddev', 'config.yaml'), `name: site1\ntype: ${kind === 'drupal' ? 'drupal11' : 'php'}\n`);
  if (kind === 'coolify') {
    fs.writeFileSync(path.join(dir, '.ddev', 'config.coolify.yaml'), 'web_environment:\n  - COOLIFY_URL=http://coolify:8080\n');
  }
  fs.writeFileSync(path.join(dir, 'cucumber.js'), SCAFFOLD);
  fs.writeFileSync(path.join(dir, 'package.json'), JSON.stringify({ name: 'site1', devDependencies: { 'webship-js': '^2.0.22' } }, null, 2));
  const scripts = path.join(root, 'core', 'scripts');
  const plugin = path.join(scripts, 'plugins', 'coolify');
  fs.mkdirSync(plugin, { recursive: true });
  fs.copyFileSync(path.join(PKG, 'testing/site.feature'), path.join(plugin, 'site.feature'));
  return { root, dir, scripts };
}

/**
 * Run bash with the plugin's functions sourced, and `ddev` and `docker` replaced by recorders of their command lines.
 * `docker exec -i` (a PHP script the app runs, read from stdin) records the script it was given (DOCKER_STDIN), as the
 * app would read it, and answers what the app would print.
 */
function bash(script: string, env: Record<string, string> = {}) {
  const fake = [
    'ddev() { echo "ddev $*" >> "${DDEV_LOG:-/dev/null}" ; return 0 ; }',
    'docker() {',
    '  echo "docker $*" >> "${DDEV_LOG:-/dev/null}" ;',
    '  if [ "$1" = exec ] && [ "$2" = -i ] ; then cat >> "${DOCKER_STDIN:-/dev/null}" ; echo "yes" ; fi ;',
    '  return 0 ;',
    '}',
  ].join('\n');
  return spawnSync('bash', ['-c', `${fake}\nsource ${FUNCTIONS}\n${script}`], { encoding: 'utf8', env: { ...process.env, ...env } });
}

test('the default accounts: the first account and a member, at example addresses, with a password the app accepts', () => {
  const r = bash('set_coolify_users ; for u in "${users[@]}" ; do n="user_${u}_name" ; m="user_${u}_mail" ; p="user_${u}_password" ; g="user_${u}_role" ; echo "${!n}|${!m}|${!p}|${!g}" ; done');
  assert.strictEqual(r.status, 0, r.stderr);
  const rows = r.stdout.trim().split('\n').map((l) => l.split('|'));
  assert.deepStrictEqual(rows.map((x) => x[0]), ['administrator', 'member']);
  assert.deepStrictEqual(rows.map((x) => x[3]), ['owner', 'member']);
  for (const [name, mail, password] of rows) {
    assert.strictEqual(mail, `${name}@example.com`);
    assert.match(password, /^(?=.*[a-z])(?=.*[A-Z])(?=.*\d)(?=.*[^A-Za-z0-9]).{8,}$/, 'upper and lower case, a number and a symbol');
  }
});

test('writing the accounts sends the password in the script the app reads from stdin, never on a command line', () => {
  const p = project('coolify');
  const log = path.join(p.root, 'ddev.log');
  const stdin = path.join(p.root, 'stdin.log');
  const r = bash('set_coolify_users ; add_coolify_users', { WORKSPACE_ROOT: p.root, WORKSPACE_SCRIPTS: p.scripts, doc_name: 'dev', PROJECT_NAME: 'site1', DDEV_LOG: log, DOCKER_STDIN: stdin });
  assert.strictEqual(r.status, 0, r.stderr + r.stdout);
  const recorded = fs.readFileSync(log, 'utf8');
  assert.doesNotMatch(recorded, /dD\.123123ddd/, 'no password on a command line');
  assert.doesNotMatch(r.stdout, /dD\.123123ddd/, 'no password in the output');
  assert.match(recorded, /docker exec -i -w \/var\/www\/html ddev-site1-coolify php/, 'the script runs in the app\'s container');
  const script = fs.readFileSync(stdin, 'utf8');
  assert.match(script, /\$password = "dD\.123123ddd";/, 'the password travels in the script');
  assert.match(script, /\["administrator", "administrator@example\.com", "owner"\]/);
  assert.match(script, /\["member", "member@example\.com", "member"\]/);
  assert.match(script, /'current_team_id' => 0/, 'each account opens Root Team at sign-in');
});

test('cancelling the default accounts removes the member and keeps the first account', () => {
  const p = project('coolify');
  const stdin = path.join(p.root, 'stdin.log');
  const r = bash('set_coolify_users ; distribution_name=coolify ; declare -f cancel_${distribution_name}_users > /dev/null && cancel_${distribution_name}_users', { WORKSPACE_ROOT: p.root, WORKSPACE_SCRIPTS: p.scripts, doc_name: 'dev', PROJECT_NAME: 'site1', DOCKER_STDIN: stdin });
  assert.strictEqual(r.status, 0, r.stderr + r.stdout);
  const script = fs.readFileSync(stdin, 'utf8');
  assert.match(script, /'member@example\.com'/);
  assert.doesNotMatch(script, /'administrator@example\.com'/);
  assert.match(script, /where\('id', '!=', 0\)/, 'the root account is never removed');
  assert.match(r.stdout, /administrator: kept/);
});

test('the builder refuses a bad name before it changes anything', () => {
  const p = project('coolify');
  const env = { WORKSPACE_ROOT: p.root, WORKSPACE_SCRIPTS: p.scripts, doc_name: 'dev', DDEV_LOG: path.join(p.root, 'ddev.log') };
  const fn = 'trim_project_name() { : ; } ; drop_database() { echo dropped ; } ; ddev_nodejs_version() { echo 24 ; } ; ddev_up() { : ; } ;';
  const name = bash(`${fn} coolify_build`, { ...env, PROJECT_NAME: 'My_Site' });
  assert.notStrictEqual(name.status, 0);
  assert.match(name.stdout, /must be small letters, digits and dashes/);
  assert.doesNotMatch(name.stdout, /dropped/, 'nothing was dropped');
});

test('the project files: the app, its database and queue, a sandboxed server, nginx in front, the secrets, the claim', () => {
  const p = project('coolify');
  const r = bash(`coolify_write_ddev_config "${p.dir}" site1`);
  assert.strictEqual(r.status, 0, r.stderr);
  const compose = fs.readFileSync(path.join(p.dir, '.ddev', 'docker-compose.coolify.yaml'), 'utf8');
  assert.match(compose, /ENGINE_IMAGE: docker:29\.10\.2-dind/);
  assert.match(compose, /image: docker\.io\/coollabsio\/coolify:4\.7\.13/);
  assert.match(compose, /container_name: ddev-\$\{DDEV_SITENAME\}-server/, 'the compose variable is written for the container tool, not expanded');
  assert.match(compose, /--requirepass \\"\$\$REDIS_PASSWORD\\"/, 'the queue\'s password comes from its environment');
  assert.doesNotMatch(compose, /docker\.sock:/, 'no socket is mounted');
  const subnet = compose.match(/subnet: (10\.213\.\d+)\.0\/24/);
  assert.ok(subnet, 'a fixed sandbox range');
  assert.match(compose, new RegExp(`host\\.docker\\.internal=${subnet![1].replace(/\./g, '\\.')}\\.10`), 'the app\'s first server is the sandbox server');
  assert.match(compose, new RegExp(`ipv4_address: ${subnet![1].replace(/\./g, '\\.')}\\.10`));
  const env = path.join(p.dir, '.ddev', '.env.coolify');
  assert.strictEqual((fs.statSync(env).mode & 0o777).toString(8), '600', 'the secrets file is the owner\'s only');
  assert.match(fs.readFileSync(env, 'utf8'), /^ROOT_USER_EMAIL=administrator@example\.com$/m);
  assert.match(fs.readFileSync(env, 'utf8'), /^AUTOUPDATE=false$/m);
  assert.match(fs.readFileSync(path.join(p.dir, '.ddev', 'server', 'Dockerfile'), 'utf8'), /PasswordAuthentication no/);
  assert.ok(fs.existsSync(path.join(p.dir, '.ddev', 'server', 'start-server.sh')));
  const nginx = fs.readFileSync(path.join(p.dir, '.ddev', 'nginx_full', 'nginx-site.conf'), 'utf8');
  assert.match(nginx, /location \/app\/ \{\n\s+set \$realtime http:\/\/coolify:6001;/);
  assert.match(nginx, /proxy_pass \$app;/);
  assert.ok(fs.existsSync(path.join(p.dir, '.ddev', 'config.coolify.yaml')));
});

test('the testing hook adds the pack, the tags, the users registry and the settings, once', () => {
  const p = project('coolify');
  const env = { WORKSPACE_ROOT: p.root, WORKSPACE_SCRIPTS: p.scripts, doc_name: 'dev', PROJECT_NAME: 'site1' };
  const first = bash(`testing_configure_coolify "${p.dir}"`, env);
  assert.strictEqual(first.status, 0, first.stderr + first.stdout);
  const pkg = JSON.parse(fs.readFileSync(path.join(p.dir, 'package.json'), 'utf8'));
  assert.strictEqual(pkg.devDependencies['@webship-js/coolify-steps'], '^2.0.0');
  const cucumber = fs.readFileSync(path.join(p.dir, 'cucumber.js'), 'utf8');
  assert.match(cucumber, /'node_modules\/webship-js\/tests\/step-definitions\/\*\*\/\*\.js',.*\n\s+'node_modules\/@webship-js\/coolify-steps\/tests\/step-definitions\/\*\*\/\*\.js',/, 'the pack after webship-js');
  assert.match(cucumber, /tags: process\.env\.CUCUMBER_TAGS \|\| 'not @wip and not @must-fail and not @first-run',/);
  assert.match(cucumber, /administrator: \{ username: 'administrator@example\.com', password: 'dD\.123123ddd', name: 'administrator' \},/, 'the handle, with the email the sign-in page asks for');
  assert.match(cucumber, /member: \{ username: 'member@example\.com', password: 'dD\.123123ddd', name: 'member' \},/);
  assert.match(cucumber, /paas: \{ deployWait:/);
  assert.match(cucumber, /process\.env\.LAUNCH_URL \|\| 'https:\/\/site1\.ddev\.site'/, 'the address of the app');
  const feature = fs.readFileSync(path.join(p.dir, 'tests', 'features', 'site.feature'), 'utf8');
  assert.match(feature, /Given I am logged in as "member"/, 'a first feature');
  // A second run adds nothing and resets nothing.
  const again = bash(`testing_configure_coolify "${p.dir}"`, env);
  assert.strictEqual(again.status, 0, again.stderr);
  assert.strictEqual(fs.readFileSync(path.join(p.dir, 'cucumber.js'), 'utf8'), cucumber, 'the second run changes nothing in cucumber.js');
});

test('the testing hook leaves a project of another platform alone', () => {
  const p = project('drupal');
  const r = bash(`testing_configure_coolify "${p.dir}"`, { WORKSPACE_ROOT: p.root, WORKSPACE_SCRIPTS: p.scripts, doc_name: 'dev', PROJECT_NAME: 'site1' });
  assert.strictEqual(r.status, 0, r.stderr);
  assert.strictEqual(fs.readFileSync(path.join(p.dir, 'cucumber.js'), 'utf8'), SCAFFOLD);
  assert.strictEqual(r.stdout, '');
});
