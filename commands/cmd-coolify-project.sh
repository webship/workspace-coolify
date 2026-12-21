#!/usr/bin/env bash

# workspace-name: Coolify (a self-hosted PaaS, with a sandboxed server of its own)

# Installed by the Coolify plugin (plugins.sh --install coolify); __WORKSPACE__ is the workspace it was
# installed into.
#
# Build a self-hosted PaaS in containers: Coolify from its official image at https://<name>.ddev.site, with its
# PostgreSQL and Redis, managing a server of the project's own (Docker in Docker with SSH, on the project's own
# network; never the host's Docker socket, never SSH to the host), each container capped at 1 GB. The first account
# is made by the app at its first start. With --install the test content of the step pack; with --add-users its
# default accounts administrator and member.

# Bootstrap.
# Find the workspace tooling from this script, so a fresh clone needs no setup.
WORKSPACE_SCRIPTS="${WORKSPACE_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../core/scripts" && pwd)}";
source ${WORKSPACE_SCRIPTS}/bootstrap.sh || exit 1 ;

# Load workspace settings.
eval $(parse_yaml ${WORKSPACE_CONFIG}/workspace.__WORKSPACE__.settings.yml);

# Distribution.
distribution_name="coolify";
distribution_title="Coolify";
distribution_webroot="public";

ARGPARSE_DESCRIPTION="Build a ${distribution_title} app in __WORKSPACE__"
# The args file comes with the plugin: core/scripts/plugins/coolify/ is where plugins.sh --install puts it.
source ${WORKSPACE_SCRIPTS}/plugins/coolify/args/arg-coolify.sh || exit 1 ;

shift $#;

coolify_build ;
