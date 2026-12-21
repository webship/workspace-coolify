---
name: coolify-scenarios
description: Write webship-js scenarios for a Coolify self-hosted PaaS in the Webship Workspace from phrases that exist — the step pack's steps by area (the sign-in page and who is signed in, the first run and its onboarding, the menu, projects and environments, the server and whether it is ready, a resource from an image with its settings, deployment, log, status, menu actions and removal, the notices and the confirmation dialogs), the handles of the users registry, the traps found on a real app, and four features that pass on an app built with the test content and the default accounts. Use when writing or fixing a scenario for the app, choosing a step for a deployment or a project, or turning a manual check of a role into a feature.
---

# coolify-scenarios

Scenarios for an app built with the Coolify plugin (`bash cmd-coolify-project.sh <site> --install
--add-users`: the app, a sandboxed server of the project's own, the test content, the default accounts) in a
container-based workspace (DDEV by default), tested with webship-js and `@webship-js/coolify-steps` once
`bash cmd-tools-testing.sh <site>` set the project up. Every phrase below exists in the pack or in webship-js; a
scenario names no platform in its phrases (a value a person reads, such as the card "Docker Image", is quoted).

## The accounts

Log in by a handle of the users registry in `cucumber.js`: `administrator` (the first account, owner of "Root
Team": everything) and `member` (a member of "Root Team": sees the projects, servers and resources; no settings, no
deletion). Each signs in with its email address. Never write a password; never create or delete an account in a
suite.

## The session and the frame

```gherkin
Given I am logged in as "member"
Given I log in as "administrator"
When I try to log in as "member" with a wrong password
Then the login should be refused with "These credentials do not match our records."
Then I should be logged in as "member"
Then I should not be logged in
When I log out
When I open "Projects" from the menu
Then the page should list "Webship"
Then I should see the notice "Application settings updated!"
```

## Projects and environments

```gherkin
Given there is no project "webship-test-project"
When I create the project "webship-test-project" described as "Made by a scenario"
When I open the project "webship-test-project"
When I create the environment "webship-test-env"
When I open the environment "production" of the project "Webship"
When I delete the environment "webship-test-env"
When I delete the project "webship-test-project"
```

## The server

```gherkin
When I open "Servers" from the menu
Then the server "localhost" should show "This is the server"
When I open the server "localhost"
Then the server should be ready
```

## A resource from an image

```gherkin
Given there is no resource "webship-test-app" in the environment "production" of the project "Webship"
When I add a resource to the environment "production" of the project "Webship"
And I choose the "Docker Image" card
And I fill in "Image name" with "nginx"
And I fill in "Tag" with "alpine"
And I press "Create application"
When I fill in "Name" with "webship-test-app"
And I save the changes
When I deploy the resource
Then the deployment should succeed within 3 minutes
And the deployment log should show "Rolling update completed."
And the resource status should be "Running"
When I choose "Stop" from the "More actions" menu
And I confirm the dialog
Then the resource status should be "Exited" within 60 seconds
When I delete the resource
Then the resource "webship-web" should show "Exited"
```

## The first run (a new instance only)

```gherkin
When I register the first account as "administrator"
Then the onboarding should show the "Choose Server Type" step
When I choose the "This machine" card
Then the onboarding should show the "Project Setup" step
When I create the suggested project
Then the setup should list "Server: localhost" as done
```

Tag such a feature `@first-run`: it runs once, in the ten minutes after a new instance starts, and the default
tags leave it out.

## Traps found on a real app

- A project with one environment opens on that environment; `I open the project` goes on to the project's own page.
- Creating an environment opens it: open the project again to see its list.
- Deleting a resource asks for its name and the signed-in account's password; `I delete the resource` and `I confirm
  the dialog` answer both, and leave the server's images ("Run Docker Cleanup" unchecked).
- A new application from an image is named after its id: rename it (`I fill in "Name" with "…"`,
  `I save the changes`).
- A deployment pulls its image on the server: give the step a length (`within 3 minutes`).
- The app's reminders cover the account menu until closed; the pack starts every page as after a person closed them.

## The book

For any automated functional testing in this work (a Gherkin feature, a step definition, choosing a
step, a test run and its failures), read the book *Automated Functional Testing Recipes* first.

- **Where.** Use the first that exists: `.claude/automated-functional-testing-recipes/` in the project,
  `~/.claude/automated-functional-testing-recipes/` (installed by webship/webship-js-ai-agent,
  webship/webship-js-skills or webship/ai-agents), or
  https://github.com/webship/webship-js-ai-agent/tree/2.0.x/automated-functional-testing-recipes
- **How.** Its `README.md` first, then the chapter that matches the task (one file per chapter,
  named by its subject), not the single complete file.
- **Which wins.** The installed webship-js package and the step pack are the source of truth for
  step phrasing. When they differ from the book, follow them and say so.
- **For Coolify.** Start with `ch07-waiting-dynamic-content.md` (waiting on the app's own signals, never on the clock),
  `ch10-authentication-authorization.md` (logins, refusals and what each role may do) and
  `ch06-form-testing-recipes.md` (the fields, messages and buttons of a form).
## Examples

Four features that pass on an app built with `--install --add-users`, in `examples/`:
`examples/session.feature`, `examples/projects.feature`, `examples/servers.feature`,
`examples/resources.feature`.
