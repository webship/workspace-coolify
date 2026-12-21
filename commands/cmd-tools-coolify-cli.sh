#!/usr/bin/env bash

# Installed by the Coolify plugin (plugins.sh --install coolify); __WORKSPACE__ is the workspace it was
# installed into.
#
# The tools of a Coolify app of this workspace, in its containers: what the app is, the docker CLI on the
# project's own server, the app's console, a restart, the app's log, what the app and its server hold, and the
# default accounts.

# Bootstrap.
WORKSPACE_SCRIPTS="${WORKSPACE_SCRIPTS:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../core/scripts" && pwd)}";
source ${WORKSPACE_SCRIPTS}/bootstrap.sh || exit 1 ;

# Load workspace settings.
eval $(parse_yaml ${WORKSPACE_CONFIG}/workspace.__WORKSPACE__.settings.yml);

distribution_name="coolify";

ARGPARSE_DESCRIPTION="The tools of a Coolify app of __WORKSPACE__: status, docker on its own server, its console, a restart, the log, the default accounts"
source ${WORKSPACE_SCRIPTS}/plugins/coolify/args/arg-coolify-cli.sh || exit 1 ;

shift $#;

coolify_cli_tool ;
