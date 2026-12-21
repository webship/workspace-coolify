#!/usr/bin/env bash

argparse "$@" <<ARGEOF || exit 1
parser.add_argument('PROJECT_NAME',
                    help='The name of the project: its folder, its DDEV project and its host name.')
parser.add_argument('-i', '--install',
                    action='store_true',
                    default=False,
                    help='Add the test content of the step pack: the project Webship with the environments production and staging, the application webship-web (from the image nginx:alpine, made, not deployed), the onboarding done, and the images a deployment uses pulled into the server. Without it the app has its first server and no project.')
parser.add_argument('-a', '--add-users',
                    action='store_true',
                    default=False,
                    help='Make the default accounts administrator (the first account, owner of Root Team) and member (a member of Root Team), with the workspace\'s shared password; each signs in with its email address (administrator@example.com, member@example.com). What the test scenarios log in as.')
parser.add_argument('-l', '--launch',
                    action='store_true',
                    default=False,
                    help='Open the app in a browser when it is ready.')
ARGEOF
