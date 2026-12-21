#!/usr/bin/env bash

# Coolify for the Webship Workspace: make a self-hosted PaaS (its official image, with its PostgreSQL and Redis) in a
# project of its own, managing a sandboxed server of its own (Docker in Docker with SSH, never the host's socket and
# never SSH to the host); with --install the test content of the step pack (a project, two environments, an
# application from an image, the images a deployment uses), and with --add-users its default accounts; run the docker
# CLI on its server and the app's console; and wire its step pack into the testing setup.
#
# Placed by `plugins.sh --install coolify` in core/scripts/plugins/coolify/functions/, where bootstrap sources it after
# the core's own functions. Everything runs in the project's containers (DDEV by default), never on the host:
#   web       nginx, sending the project's address to the app (/app and /terminal/ws to its realtime and terminal
#             servers, WebSockets);
#   coolify   the app, from the official image (dashboard 8080, realtime 6001, terminal 6002);
#   postgres  its database; redis its queue;
#   server    the app's one server: Docker in Docker with an SSH server, at a fixed address of the project's own
#             "sandbox" network. The app's container maps the name the app gives its first server
#             (host.docker.internal) to that address, and the builder checks it and sets the server's address to it.
# Each container is capped at 1 GB. The app's passwords and keys are in .ddev/.env.coolify, a file only its owner
# reads; a password never goes on a command line.
#
# DDEV has no project type for it, so a project is recognised by a file (.ddev/config.coolify.yaml, written by the
# builder), and four names are the ones the core's tools look for:
#   set_coolify_users          the default accounts               (cmd-tools-add-users.sh <project> coolify)
#   add_coolify_users          write them into the app            (the same tool, and --add-users of the builder)
#   cancel_coolify_users       remove them                        (cmd-tools-cancel-users.sh <project> coolify)
#   testing_configure_coolify  the step pack in the testing stack (cmd-tools-testing.sh <project>)

# The step pack the app is tested with and the release line it is required at.
readonly COOLIFY_STEPS_PACKAGE='@webship-js/coolify-steps';
readonly COOLIFY_STEPS_VERSION='^2.0.0';

# The releases of the images: the app, its database and queue (the ones its own installer uses), and the Docker
# engine of its server.
readonly COOLIFY_VERSION="${COOLIFY_VERSION:-4.7.13}";
readonly COOLIFY_ENGINE_VERSION="${COOLIFY_ENGINE_VERSION:-29.10.2}";
readonly COOLIFY_DB_IMAGE="${COOLIFY_DB_IMAGE:-postgres:15-alpine}";
readonly COOLIFY_REDIS_IMAGE="${COOLIFY_REDIS_IMAGE:-redis:7-alpine}";

# The image of the application of the test content.
readonly COOLIFY_SEED_IMAGE='nginx:alpine';

# The default accounts, the ones a scenario logs in as: administrator is the first account (the root account, owner
# of "Root Team", the instance's administrator); member is a member of "Root Team". Accounts are configuration,
# created once in the app; a test suite never creates or deletes one. The sign-in page asks for the email address,
# and the account menu shows the name.
function set_coolify_users() {
  users=(administrator member);
  local u ;
  for u in "${users[@]}" ; do
    printf -v "user_${u}_name" '%s' "${u}" ;
    printf -v "user_${u}_mail" '%s' "${u}@example.com" ;
    printf -v "user_${u}_password" '%s' 'dD.123123ddd' ;
  done
  user_administrator_role='owner' ;
  user_member_role='member' ;
}

# Is this folder a Coolify project? The builder leaves .ddev/config.coolify.yaml in it.
function coolify_is_project() {
  [ -f "${1}/.ddev/config.coolify.yaml" ] ;
}

# Go to the project a tool was asked about, or say why not.
function coolify_enter_project() {
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}";
  if [ ! -d "${project_path}" ] ; then
    echo "No project ${PROJECT_NAME} in ${WORKSPACE_ROOT}/${doc_name}." ;
    return 1 ;
  fi
  if ! coolify_is_project "${project_path}" ; then
    echo "${doc_name}/${PROJECT_NAME} is not a Coolify project (it has no .ddev/config.coolify.yaml)." ;
    return 1 ;
  fi
  cd "${project_path}" || return 1 ;
}

# The /24 range of the project's sandbox network (a fixed range, so the server's address is known before the start),
# from the project's name; the server is at .10.
function coolify_subnet() {
  echo "10.213.$(( $(printf '%s' "$1" | cksum | cut -d' ' -f1) % 200 + 20 )).0/24" ;
}

# The files the container tool is told about the project: the app, its database, its queue and its server as
# services, the server's image, nginx in front of the app, the app's settings and secrets, and the plugin's claim.
function coolify_write_ddev_config() {
  local project_path="$1" project_name="$2" subnet server_ip ;
  subnet="$(coolify_subnet "${project_name}")" ;
  server_ip="${subnet%.*}.10" ;
  mkdir -p "${project_path}/.ddev/nginx_full" "${project_path}/.ddev/server" "${project_path}/public" || return 1 ;
  cat > "${project_path}/.ddev/config.coolify.yaml" <<YAMLEOF
# Coolify in this project. Written by the Coolify builder of the workspace; build again rather than editing by hand.
# The web container serves no files of its own: its nginx sends the project's address to the app (the "coolify"
# service, .ddev/docker-compose.coolify.yaml), which manages the project's own server (the "server" service, at
# ${server_ip} on the project's sandbox network). COOLIFY_URL is where the app answers inside the project.
web_environment:
  - COOLIFY_URL=http://coolify:8080
YAMLEOF
  cat > "${project_path}/.ddev/docker-compose.coolify.yaml" <<YAMLEOF
# Written by the Coolify builder of the workspace.
#   server    the app's one server: Docker in Docker with an SSH server (.ddev/server/), at ${server_ip} of the
#             project's sandbox network; the app reaches it over SSH with the key pair its first start makes in the
#             volume they share. Nothing is published on the host, and the host's Docker socket is never mounted.
#   coolify   the app, from its official image; its container maps host.docker.internal (the name the app gives its
#             first server) to the server, ahead of the host's own entry.
#   postgres  its database; redis its queue.
# The passwords and keys are in .ddev/.env.coolify (only its owner reads it). Each container is capped at 1 GB.
services:
  web:
    mem_limit: 1g
  server:
    build:
      context: ./server
      args:
        ENGINE_IMAGE: docker:${COOLIFY_ENGINE_VERSION}-dind
    image: webship-paas-server:\${DDEV_SITENAME}
    container_name: ddev-\${DDEV_SITENAME}-server
    privileged: true
    restart: "no"
    environment:
      DOCKER_TLS_CERTDIR: ""
    mem_limit: 1g
    networks:
      default:
      sandbox:
        ipv4_address: ${server_ip}
    labels:
      com.ddev.site-name: \${DDEV_SITENAME}
      com.ddev.approot: \${DDEV_APPROOT}
    volumes:
      - server-docker:/var/lib/docker
      - server-data:/data
      - app-ssh:/app-ssh
    healthcheck:
      test: ["CMD-SHELL", "test -s /root/.ssh/authorized_keys && docker info > /dev/null 2>&1"]
      interval: 3s
      retries: 60
      timeout: 5s
  postgres:
    image: ${COOLIFY_DB_IMAGE}
    container_name: ddev-\${DDEV_SITENAME}-postgres
    restart: "no"
    env_file:
      - .env.coolify
    mem_limit: 1g
    labels:
      com.ddev.site-name: \${DDEV_SITENAME}
      com.ddev.approot: \${DDEV_APPROOT}
    volumes:
      - app-db:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U coolify -d coolify"]
      interval: 3s
      retries: 40
      timeout: 3s
  redis:
    image: ${COOLIFY_REDIS_IMAGE}
    container_name: ddev-\${DDEV_SITENAME}-redis
    restart: "no"
    env_file:
      - .env.coolify
    command: ["sh", "-c", "exec redis-server --save 20 1 --loglevel warning --requirepass \"\$\$REDIS_PASSWORD\""]
    mem_limit: 1g
    labels:
      com.ddev.site-name: \${DDEV_SITENAME}
      com.ddev.approot: \${DDEV_APPROOT}
    volumes:
      - app-redis:/data
    healthcheck:
      test: ["CMD-SHELL", "redis-cli -a \"\$\$REDIS_PASSWORD\" --no-auth-warning ping | grep -q PONG"]
      interval: 3s
      retries: 40
      timeout: 3s
  coolify:
    image: docker.io/coollabsio/coolify:${COOLIFY_VERSION}
    container_name: ddev-\${DDEV_SITENAME}-coolify
    restart: "no"
    working_dir: /var/www/html
    env_file:
      - .env.coolify
    environment:
      APP_ENV: production
      PHP_MEMORY_LIMIT: 256M
      PHP_FPM_PM_CONTROL: dynamic
      PHP_FPM_PM_START_SERVERS: "1"
      PHP_FPM_PM_MIN_SPARE_SERVERS: "1"
      PHP_FPM_PM_MAX_SPARE_SERVERS: "4"
      PUSHER_BACKEND_PORT: "6001"
      DB_HOST: postgres
      REDIS_HOST: redis
    expose:
      - "8080"
      - "6001"
      - "6002"
    mem_limit: 1g
    extra_hosts:
      - host.docker.internal=${server_ip}
    networks:
      default:
      sandbox:
    depends_on:
      server:
        condition: service_healthy
      postgres:
        condition: service_healthy
      redis:
        condition: service_healthy
    labels:
      com.ddev.site-name: \${DDEV_SITENAME}
      com.ddev.approot: \${DDEV_APPROOT}
    volumes:
      - app-ssh:/var/www/html/storage/app/ssh
      - app-applications:/var/www/html/storage/app/applications
      - app-databases:/var/www/html/storage/app/databases
      - app-services:/var/www/html/storage/app/services
      - app-backups:/var/www/html/storage/app/backups
networks:
  sandbox:
    ipam:
      config:
        - subnet: ${subnet}
volumes:
  server-docker:
  server-data:
  app-ssh:
  app-db:
  app-redis:
  app-applications:
  app-databases:
  app-services:
  app-backups:
YAMLEOF
  cat > "${project_path}/.ddev/server/Dockerfile" <<'DOCKEREOF'
# Written by the Coolify builder of the workspace. The app's one server: a Docker engine of its own (Docker in Docker)
# with an SSH server, which is how the app reaches every server. Root signs in with a key only, never a password. The
# tools the app checks for on a server (curl, git, jq) are in the image, so its check installs nothing.
ARG ENGINE_IMAGE=docker:29.10.2-dind
FROM ${ENGINE_IMAGE}
RUN apk add --no-cache openssh-server openssh-keygen bash curl git jq \
 && ssh-keygen -A \
 && sed -i 's/^root:!/root:*/' /etc/shadow \
 && mkdir -p /root/.ssh /data/coolify \
 && chmod 700 /root/.ssh \
 && printf '%s\n' 'PermitRootLogin prohibit-password' 'PasswordAuthentication no' 'KbdInteractiveAuthentication no' 'AllowTcpForwarding yes' 'MaxSessions 50' 'MaxStartups 50:30:100' > /etc/ssh/sshd_config.d/webship.conf
COPY start-server.sh /usr/local/bin/start-server.sh
RUN chmod 755 /usr/local/bin/start-server.sh
EXPOSE 22
ENTRYPOINT ["/usr/local/bin/start-server.sh"]
DOCKEREOF
  cat > "${project_path}/.ddev/server/start-server.sh" <<'STARTEOF'
#!/bin/sh
# Written by the Coolify builder of the workspace. Starts the server: its SSH server, then its Docker engine. The
# first start makes the app's key pair in the volume they share (the app's storage/app/ssh) and keeps the public key
# beside the keys folder (the app rewrites that folder from its database at each start); every start lets it in.
set -eu
KEY=/app-ssh/keys/id.root@host.docker.internal
mkdir -p /app-ssh/keys /app-ssh/mux
if [ ! -s /app-ssh/authorized-key.pub ]; then
  rm -f "$KEY" "$KEY.pub"
  ssh-keygen -t ed25519 -q -N '' -C coolify -f "$KEY"
  mv "$KEY.pub" /app-ssh/authorized-key.pub
  chmod 600 "$KEY"
fi
install -m 600 /app-ssh/authorized-key.pub /root/.ssh/authorized_keys
chown -R 9999:9999 /app-ssh
chmod 700 /app-ssh /app-ssh/keys /app-ssh/mux
/usr/sbin/sshd -e
exec dockerd-entrypoint.sh dockerd --host=unix:///var/run/docker.sock
STARTEOF
  chmod 755 "${project_path}/.ddev/server/start-server.sh" ;
  cat > "${project_path}/.ddev/nginx_full/nginx-site.conf" <<'NGINXEOF'
# Written by the Coolify builder of the workspace. Every request goes to the app (the "coolify" service): /app and
# /apps to its realtime server (WebSockets: the dashboard's live updates), /terminal/ws to its terminal server, the
# rest to the dashboard. DDEV's router ends HTTPS and forwards plain HTTP here, so the app is told the scheme the
# router forwarded.
map $http_x_forwarded_proto $forwarded_scheme {
    default $http_x_forwarded_proto;
    ''      $scheme;
}

map $http_upgrade $connection_upgrade {
    default upgrade;
    ''      close;
}

server {
    listen 80 default_server;
    listen 443 ssl default_server;

    ssl_certificate /etc/ssl/certs/master.crt;
    ssl_certificate_key /etc/ssl/certs/master.key;
    include /etc/nginx/monitoring.conf;
    error_log /dev/stdout info;
    access_log /var/log/nginx/access.log;
    client_max_body_size 64m;

    resolver 127.0.0.11 valid=10s ipv6=off;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-Proto $forwarded_scheme;
    proxy_set_header X-Forwarded-Host $host;
    proxy_set_header X-Forwarded-Port 443;
    proxy_set_header X-Forwarded-For $remote_addr;
    proxy_set_header X-Real-IP $remote_addr;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection $connection_upgrade;
    proxy_http_version 1.1;
    proxy_read_timeout 300;

    location /app/ {
        set $realtime http://coolify:6001;
        proxy_pass $realtime;
    }

    location /apps/ {
        set $realtime_api http://coolify:6001;
        proxy_pass $realtime_api;
    }

    location /terminal/ws {
        set $terminal http://coolify:6002;
        proxy_pass $terminal;
    }

    location / {
        set $app http://coolify:8080;
        proxy_pass $app;
        proxy_buffering off;
    }
}
NGINXEOF
  printf '%s\n' '<!doctype html><title>Self-hosted PaaS</title><p>Every request of this project goes to the self-hosted PaaS.</p>' > "${project_path}/public/index.html" ;
  # The app's settings and secrets, made once, in a file only its owner reads. The first account is made by the app
  # at its first start from ROOT_USER_*, with the workspace's shared password (python3 reads it from the
  # environment, never from a command line).
  if [ ! -s "${project_path}/.ddev/.env.coolify" ] ; then
    set_coolify_users ;
    ( umask 077 ; COOLIFY_ROOT_PASSWORD="${user_administrator_password}" python3 - > "${project_path}/.ddev/.env.coolify" <<'PYEOF'
import base64, os, secrets
db = secrets.token_hex(16)
print("\n".join([
    "APP_NAME=Coolify", "APP_ID=" + secrets.token_hex(16),
    "APP_KEY=base64:" + base64.b64encode(secrets.token_bytes(32)).decode(),
    "DB_CONNECTION=pgsql", "DB_USERNAME=coolify", "DB_DATABASE=coolify", "DB_PASSWORD=" + db,
    "POSTGRES_USER=coolify", "POSTGRES_DB=coolify", "POSTGRES_PASSWORD=" + db,
    "REDIS_PASSWORD=" + secrets.token_hex(16),
    "PUSHER_APP_ID=" + secrets.token_hex(16), "PUSHER_APP_KEY=" + secrets.token_hex(16),
    "PUSHER_APP_SECRET=" + secrets.token_hex(16),
    "AUTOUPDATE=false", "REGISTRY_URL=docker.io",
    "ROOT_USERNAME=administrator", "ROOT_USER_EMAIL=administrator@example.com",
    "ROOT_USER_PASSWORD=" + os.environ["COOLIFY_ROOT_PASSWORD"],
]))
PYEOF
    ) || return 1 ;
  fi
}

# A command in a container of the project, with stdin closed: an open stdin pipe keeps some tools waiting for input
# when a builder runs in the background.
function coolify_web() { ddev exec "$*" < /dev/null ; }
function coolify_server() { ddev exec -s server "$*" < /dev/null ; }

# The name of the app's container (ddev-<project>-coolify), from the project's own config.
function coolify_container() {
  local name ;
  name="$(sed -n 's/^name:[[:space:]]*"\{0,1\}\([A-Za-z0-9._-]*\)"\{0,1\}[[:space:]]*$/\1/p' .ddev/config.yaml | head -n 1)" ;
  echo "ddev-${name:-${PROJECT_NAME}}-coolify" ;
}

# A PHP script run in the app with the app booted, read from stdin (a password in it never goes on a command line).
# $password is the workspace's shared password, $seedImage the image of the test content.
function coolify_php() {
  set_coolify_users ;
  {
    printf '%s\n' '<?php' 'require "vendor/autoload.php";' '$app = require "bootstrap/app.php";' \
      '$app->make(Illuminate\Contracts\Console\Kernel::class)->bootstrap();' ;
    printf '$password = %s;\n' "$(COOLIFY_PW="${user_administrator_password}" python3 -c 'import json,os; print(json.dumps(os.environ["COOLIFY_PW"]))')" ;
    printf '$seedImage = %s;\n' "$(python3 -c 'import json,sys; print(json.dumps(sys.argv[1]))' "${COOLIFY_SEED_IMAGE}")" ;
    printf '%s\n' "$1" ;
  } | docker exec -i -w /var/www/html "$(coolify_container)" php ;
}

# Wait until the app answers and has seeded itself (its database, the "localhost" server, the first account).
function coolify_wait() {
  local i ;
  for i in $(seq 1 150) ; do
    if coolify_web 'curl -fsS -o /dev/null --max-time 5 http://coolify:8080/api/health' > /dev/null 2>&1 \
      && coolify_php 'echo App\Models\Server::find(0) ? "yes" : "no";' 2> /dev/null | grep -q yes ; then
      return 0 ;
    fi
    sleep 2 ;
  done
  echo "The app did not answer or did not seed itself; the last lines of its log:" ;
  ddev logs -s coolify --tail 30 < /dev/null 2>&1 | tail -30 ;
  return 1 ;
}

# The app's first server must be the project's own: the name the app gave it resolves to the server service, never
# the host; then its address is set to the server's own.
function coolify_claim_server() {
  local server_ip resolved ;
  server_ip="$(coolify_subnet "$1")" ; server_ip="${server_ip%.*}.10" ;
  resolved="$(docker exec "$(coolify_container)" getent hosts host.docker.internal | awk '{print $1}' | head -n 1)" ;
  if [ "${resolved}" != "${server_ip}" ] ; then
    echo "The app's first server resolves to ${resolved:-nothing}, not to the project's server (${server_ip}): stopping the project." ;
    ddev stop < /dev/null ;
    return 1 ;
  fi
  coolify_php "\$server = App\\Models\\Server::find(0); \$server->forceFill(['ip' => '${server_ip}'])->save(); echo '  the first server is the project\\'s own: root@${server_ip}' . PHP_EOL;" ;
  coolify_server 'docker network inspect coolify > /dev/null 2>&1 || docker network create --attachable coolify > /dev/null' ;
}

# The release of the app.
function coolify_release() {
  coolify_php 'echo config("constants.coolify.version");' 2>/dev/null || echo 'not answering' ;
}

# The test content of the step pack: the project "Webship" with the environments "production" and "staging", the
# application "webship-web" (from nginx:alpine, made, not deployed), the onboarding done, auto-update off; and the
# images a deployment uses, pulled into the server. The scenarios read these and leave them as they are.
function coolify_add_test_content() {
  coolify_php '
use App\Models\Project; use App\Models\Environment; use App\Models\Application; use App\Models\StandaloneDocker; use App\Models\Team; use App\Models\InstanceSettings;
$team = Team::find(0);
$team->forceFill(["show_boarding" => false])->save();
foreach (App\Models\User::pluck("id") as $id) { Illuminate\Support\Facades\Cache::forget("user:{$id}:team:0"); }
InstanceSettings::get()->forceFill(["is_auto_update_enabled" => false])->save();
$project = Project::where("team_id", 0)->where("name", "Webship")->first() ?: Project::create(["name" => "Webship", "description" => "The test content of the step pack", "team_id" => 0]);
foreach (["production", "staging"] as $name) {
  if (! $project->environments()->where("name", $name)->exists()) { Environment::create(["name" => $name, "project_id" => $project->id]); }
}
$production = $project->environments()->where("name", "production")->first();
if (! Application::where("name", "webship-web")->where("environment_id", $production->id)->exists()) {
  $image = explode(":", $seedImage);
  (new Application)->forceFill(["name" => "webship-web", "description" => "made by the build of the test site", "build_pack" => "dockerimage",
    "docker_registry_image_name" => $image[0], "docker_registry_image_tag" => $image[1] ?? "latest", "ports_exposes" => "80",
    "git_repository" => "coollabsio/coolify", "git_branch" => "main", "environment_id" => $production->id,
    "destination_id" => StandaloneDocker::find(0)->id, "destination_type" => StandaloneDocker::class])->save();
}
echo "  the project Webship: production, staging; the application webship-web\n";
' || return 1 ;
  local helper ;
  helper="$(coolify_php 'echo config("constants.coolify.helper_image") . ":" . getHelperVersion();')" ;
  coolify_server "docker pull -q ${helper}" > /dev/null || return 1 ;
  coolify_server "docker pull -q ${COOLIFY_SEED_IMAGE}" > /dev/null || return 1 ;
  echo "  the server holds the helper image ${helper} and ${COOLIFY_SEED_IMAGE}" ;
}

# Was the test content added (--install)? The app then has the project "Webship".
function coolify_is_installed() {
  coolify_php 'echo App\Models\Project::where("name", "Webship")->exists() ? "yes" : "no";' 2>/dev/null | grep -q yes ;
}

# Build a Coolify project from nothing: the containers, the first account (the app makes it at its first start), the
# server claimed, and with --install the test content of the step pack, with --add-users the default accounts.
function coolify_build() {
  trim_project_name ;
  if ! [[ "${PROJECT_NAME}" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]] ; then
    echo "The project name \"${PROJECT_NAME}\" must be small letters, digits and dashes: it is the host name of the app." ;
    exit 1 ;
  fi
  local project_path="${WORKSPACE_ROOT}/${doc_name}/${PROJECT_NAME}" ;

  cd ${WORKSPACE_ROOT}/${doc_name} || exit 1 ;

  drop_database ;
  rm -rf "${PROJECT_NAME}" ;
  mkdir -p "${PROJECT_NAME}" ;
  cd "${project_path}" || exit 1 ;

  # nginx in the web container (in front of the app), no database container of DDEV's.
  ddev config --project-type=php --docroot=public --webserver-type=nginx-fpm --project-name=${PROJECT_NAME} \
    --omit-containers=db --nodejs-version=$(ddev_nodejs_version) < /dev/null || exit 1 ;
  coolify_write_ddev_config "${project_path}" "${PROJECT_NAME}" || exit 1 ;
  ddev_up start -y || exit 1 ;
  coolify_wait || exit 1 ;
  coolify_claim_server "${PROJECT_NAME}" || exit 1 ;

  if [ "${INSTALL}" == 'yes' ] ; then
    coolify_add_test_content || { echo "The test content could not be made." ; exit 1 ; } ;
  fi
  if [ "${ADD_USERS}" == 'yes' ] ; then
    set_coolify_users ;
    add_coolify_users || exit 1 ;
    cd "${project_path}" || exit 1 ;
  fi
  echo "${doc_name} ${PROJECT_NAME} has been built: Coolify $(coolify_release), managing the project's own server (Docker ${COOLIFY_ENGINE_VERSION})." ;
  echo "Go to https://${PROJECT_NAME}.ddev.site (administrator@example.com, the workspace's shared password)" ;

  if [ "${LAUNCH}" == 'yes' ] ; then
    ddev launch ;
  fi

  cd ${WORKSPACE_ROOT}/${doc_name};
}

# Write the default accounts into the app: administrator is the first account (its name and password set back, the
# owner of "Root Team"); every other account a member of "Root Team", which is the team it opens at sign-in. The
# onboarding is marked done.
function add_coolify_users() {
  coolify_enter_project || return 1 ;
  local u n m r list="" ;
  for u in "${users[@]}" ; do
    n="user_${u}_name"; m="user_${u}_mail"; r="user_${u}_role";
    echo " ---------------------------------------------------------------- ";
    echo "      User name: ${!n}";
    echo "          Email: ${!m}";
    echo "           Role: ${!r:-member}";
    echo " ================================================================= ";
    list="${list}[\"${!n}\", \"${!m}\", \"${!r:-member}\"], " ;
  done
  coolify_php "
use App\\Models\\User; use App\\Models\\Team; use Illuminate\\Support\\Facades\\Hash;
\$team = Team::find(0);
foreach ([${list}] as [\$name, \$email, \$role]) {
  \$user = User::where('email', \$email)->first();
  if (! \$user && \$role === 'owner') { \$user = User::find(0) ?: (new User)->forceFill(['id' => 0]); }
  if (! \$user) { \$user = new User; }
  \$user->forceFill(['name' => \$name, 'email' => \$email, 'password' => Hash::make(\$password), 'email_verified_at' => now(), 'force_password_reset' => false])->save();
  if (\$user->teams()->where('team_id', 0)->exists()) { \$user->teams()->updateExistingPivot(0, ['role' => \$role]); } else { \$user->teams()->attach(\$team, ['role' => \$role]); }
  \$user->forceFill(['current_team_id' => 0])->save();
  Illuminate\\Support\\Facades\\Cache::forget('user:' . \$user->id . ':team:0');
}
\$team->forceFill(['show_boarding' => false])->save();
" || { cd ${WORKSPACE_ROOT}/${doc_name}; return 1 ; } ;
  echo "The password is the workspace's shared test password; each account signs in with its email address." ;
  cd ${WORKSPACE_ROOT}/${doc_name};
}

# Remove the default accounts from the app, all but the first account (the root account the app keeps).
function cancel_coolify_users() {
  coolify_enter_project || return 1 ;
  local u m emails="" ;
  for u in "${users[@]}" ; do
    m="user_${u}_mail" ;
    [ "${u}" == 'administrator' ] && { echo "  administrator: kept (the root account)" ; continue ; } ;
    emails="${emails}'${!m}', " ;
  done
  coolify_php "
foreach ([${emails}] as \$email) {
  \$user = App\\Models\\User::where('email', \$email)->where('id', '!=', 0)->first();
  if (\$user) { \$user->teams()->detach(); \$user->delete(); echo '  ' . \$email . ': removed' . PHP_EOL; }
}
" ;
  cd ${WORKSPACE_ROOT}/${doc_name};
}

# What the app and its server hold, one sorted line each, to compare test runs. The app's own helpers on the server
# (its proxy, its metrics agent and their images) are left out: they come and go on the app's own schedule. The app
# removes what a deleted resource ran in a job of its queue, so the counts wait (at most two minutes) for its queues
# to empty first.
function coolify_counts() {
  local i ;
  for i in $(seq 1 60) ; do
    [ "$(coolify_php 'echo Illuminate\Support\Facades\Queue::size("high") + Illuminate\Support\Facades\Queue::size("default");' 2>/dev/null)" = "0" ] && break ;
    sleep 2 ;
  done
  coolify_php '
use App\Models\User; use App\Models\Team; use App\Models\Project; use App\Models\Environment; use App\Models\Application; use App\Models\Server; use App\Models\Service;
$line = fn ($label, $items) => print($label . ": " . (count($items) ? implode(" ", collect($items)->sort()->values()->all()) : "none") . "\n");
$line("accounts", User::all()->map(fn ($u) => $u->email . "(" . ($u->teams()->where("team_id", 0)->first()?->pivot->role ?? "-") . ")")->all());
$line("teams", Team::pluck("name")->all());
$line("projects", Project::pluck("name")->all());
$line("environments", Environment::with("project")->get()->map(fn ($e) => $e->project->name . "/" . $e->name)->all());
$line("applications", Application::pluck("name")->all());
$line("services", Service::pluck("name")->all());
$line("servers", Server::pluck("name")->all());
' ;
  echo "containers: $(coolify_server 'docker ps -a --format "{{.Names}}:{{.State}}"' | grep -Ev '^coolify-(proxy|sentinel)' | sort | tr '\n' ' ')" ;
  echo "images: $(coolify_server 'docker image ls --format "{{.Repository}}"' | grep -Ev '^(coollabsio/sentinel|traefik|busybox)$' | sort -u | tr '\n' ' ')" ;
}

# What cmd-tools-coolify-cli.sh does: the first of --docker, --artisan, --restart, --logs, --counts, --add-users,
# --cancel-users that was asked for; with none of them, what the app is.
function coolify_cli_tool() {
  trim_project_name ;
  coolify_enter_project || exit 1 ;

  if ! ddev describe -j 2>/dev/null | grep -q '"status":"running"' ; then
    ddev start -y < /dev/null || exit 1 ;
  fi

  if [ ! "${DOCKER}" == '_none_' ] ; then
    # Unquoted on purpose: --docker "ps -a" is a command and its arguments, run on the project's own server.
    coolify_server "docker ${DOCKER}" ;
    exit $? ;
  fi
  if [ ! "${ARTISAN}" == '_none_' ] ; then
    # The app's own console, in its container (as its own user).
    ddev exec -s coolify "php artisan ${ARTISAN}" < /dev/null ;
    exit $? ;
  fi

  if [ "${RESTART}" == 'yes' ] ; then
    ddev restart < /dev/null || exit 1 ;
    coolify_wait || exit 1 ;
    echo "Coolify $(coolify_release): served again at https://${PROJECT_NAME}.ddev.site" ;
  elif [ "${LOGS}" == 'yes' ] ; then
    ddev logs -s coolify --tail 100 < /dev/null ;
  elif [ "${COUNTS}" == 'yes' ] ; then
    coolify_counts || exit 1 ;
  elif [ "${ADD_USERS}" == 'yes' ] ; then
    set_coolify_users ;
    add_coolify_users || exit 1 ;
  elif [ "${CANCEL_USERS}" == 'yes' ] ; then
    set_coolify_users ;
    cancel_coolify_users || exit 1 ;
  else
    echo "${doc_name}/${PROJECT_NAME}: Coolify $(coolify_release) at https://${PROJECT_NAME}.ddev.site" ;
    echo "Server: Docker $(coolify_server 'docker version --format "{{.Server.Version}}"' 2>/dev/null || echo 'not answering') (the project's own, Docker in Docker with SSH)" ;
    if coolify_is_installed ; then echo "Test content: ${COOLIFY_STEPS_PACKAGE}" ; else echo "Test content: none (build again with --install)" ; fi
    echo "Holds:" ;
    coolify_counts ;
  fi
  cd ${WORKSPACE_ROOT}/${doc_name};
}

# The step pack in the testing stack of a Coolify project. The core's testing_configure calls this in the project
# folder once webship-js is scaffolded and before the dependencies are installed; for a project that is not Coolify it
# changes nothing.
#
# It adds the pack to package.json, lists its step definitions in cucumber.js after webship-js's own, gives
# cucumber.js the tags that keep the pack's assertions that must fail and its first-run feature out of a normal run,
# the users registry of the default accounts (a handle a scenario reads, mapped to the email address the sign-in page
# asks for and the name the account menu shows), the browser noise to leave out, and the address of the app, and
# writes a first feature when the project has none of its own. Every part is skipped when it is already there, so a
# second run adds what the first missed and never resets a suite.
function testing_configure_coolify() {
  local project_path="$1";
  coolify_is_project "${project_path}" || return 0 ;
  if [ ! -f "${project_path}/cucumber.js" ] || [ ! -f "${project_path}/package.json" ] ; then
    echo "  Coolify: cucumber.js is not here yet — run the testing setup again once webship-js is scaffolded." ;
    return 1 ;
  fi

  echo "Adding the Coolify step pack (${COOLIFY_STEPS_PACKAGE} ${COOLIFY_STEPS_VERSION}).";
  set_coolify_users ;
  local registry="" user user_name user_mail user_password ;
  for user in "${users[@]}" ; do
    user_name="user_${user}_name"; user_mail="user_${user}_mail"; user_password="user_${user}_password";
    registry="${registry}${user}|${!user_mail}|${!user_password}|${!user_name}"$'\n' ;
  done

  local site_name ;
  site_name="$(sed -n 's/^name:[[:space:]]*"\{0,1\}\([A-Za-z0-9._-]*\)"\{0,1\}[[:space:]]*$/\1/p' "${project_path}/.ddev/config.yaml" | head -n 1)" ;

  python3 - "${project_path}" "${COOLIFY_STEPS_PACKAGE}" "${COOLIFY_STEPS_VERSION}" "${registry}" "https://${site_name:-${PROJECT_NAME}}.ddev.site" <<'PYEOF' || return 1
import json, re, sys

project, pack, version, registry, address = sys.argv[1:6]

pkg_file = project + '/package.json'
pkg = json.load(open(pkg_file))
if pack not in pkg.get('dependencies', {}) and pack not in pkg.get('devDependencies', {}):
    pkg.setdefault('devDependencies', {})[pack] = version
    open(pkg_file, 'w').write(json.dumps(pkg, indent=2) + '\n')
    print('  package.json: %s %s' % (pack, version))

cucumber_file = project + '/cucumber.js'
src = open(cucumber_file).read()
before = src

if ('node_modules/%s/' % pack) not in src:
    line = "'node_modules/%s/tests/step-definitions/**/*.js'," % pack
    core = re.search(r"^([ \t]*)'node_modules/webship-js/tests/step-definitions/[^']*',.*$", src, re.M)
    opening = re.search(r"^([ \t]*)require:[ \t]*\[[ \t]*$", src, re.M)
    if core:
        src = src[:core.end()] + '\n' + core.group(1) + line + src[core.end():]
    elif opening:
        src = src[:opening.end()] + '\n' + opening.group(1) + '  ' + line + src[opening.end():]
    else:
        sys.exit("  cucumber.js has no require list this can add to. Add this line to it:\n    " + line)
    print('  cucumber.js: the step definitions of %s' % pack)

if not re.search(r"^[ \t]*tags:", src, re.M):
    default = re.search(r"^([ \t]*)default:[ \t]*\{[ \t]*$", src, re.M)
    if default:
        pad = default.group(1) + '  '
        block = [
            pad + "// The pack's assertions that must fail and the first run of a new instance are no part of a normal run.",
            pad + "tags: process.env.CUCUMBER_TAGS || 'not @wip and not @must-fail and not @first-run',",
        ]
        src = src[:default.end()] + '\n' + '\n'.join(block) + src[default.end():]
        print('  cucumber.js: the tags that keep the assertions that must fail and the first run out of a normal run')

world = re.search(r"^([ \t]*)worldParameters:[ \t]*\{[ \t]*$", src, re.M)
if not world:
    sys.exit("  cucumber.js has no worldParameters block to add the users registry to.")
pad = world.group(1) + '  '
additions = []
if not re.search(r"^[ \t]*users:[ \t]*\{", src, re.M):
    rows = [r.split('|') for r in registry.splitlines() if r.strip()]
    additions += [
        pad + "// The users registry: a handle a scenario reads, mapped to the email address the sign-in page asks for and",
        pad + "// the name the account menu shows (the default accounts: cmd-tools-coolify-cli.sh --add-users).",
        pad + "// WEBSHIP_USER_<HANDLE>_USERNAME and _PASSWORD replace them.",
        pad + "users: {",
    ]
    for handle, mail, password, name in rows:
        additions.append(pad + "  %s: { username: '%s', password: '%s', name: '%s' }," % (handle, mail, password, name))
    additions.append(pad + "},")
    print('  cucumber.js: the users registry (%s)' % ', '.join(r[0] for r in rows))
if not re.search(r"^[ \t]*paas:[ \t]*\{", src, re.M):
    additions += [
        pad + "// The settings of the step pack: how long a deployment may take (seconds), the app's reminders closed.",
        pad + "paas: { deployWait: Number(process.env.PAAS_DEPLOY_WAIT) || 180, closeReminders: true },",
    ]
    print('  cucumber.js: the settings of the step pack (paas)')
if additions:
    src = src[:world.end()] + '\n' + '\n'.join(additions) + src[world.end():]

# A deployment makes its network on the machine running the browser, which logs "net::ERR_NETWORK_CHANGED".
m = re.search(r"ignore:[ \t]*'([^']*)'", src)
if m and 'ERR_NETWORK_CHANGED' not in m.group(1):
    src = src[:m.start(1)] + (m.group(1) + '|ERR_NETWORK_CHANGED' if m.group(1) else 'ERR_NETWORK_CHANGED') + src[m.end(1):]
    print('  cucumber.js: the browser noise of a deployment left out (ERR_NETWORK_CHANGED)')

placeholder = "process.env.LAUNCH_URL || 'http://localhost:8080'"
if placeholder in src:
    src = src.replace(placeholder, "process.env.LAUNCH_URL || '%s'" % address)
    print('  cucumber.js: the address of the site (%s)' % address)

if src != before:
    open(cucumber_file, 'w').write(src)
PYEOF

  # A first feature, when the project has none for the app yet.
  local feature="${WORKSPACE_SCRIPTS}/plugins/coolify/site.feature" ;
  if [ -f "${feature}" ] && [ ! -f "${project_path}/tests/features/site.feature" ] ; then
    mkdir -p "${project_path}/tests/features" && cp "${feature}" "${project_path}/tests/features/site.feature" \
      && echo "  tests/features/site.feature: a first feature for the sign-in, the accounts, the server and the resources" ;
  fi
}
