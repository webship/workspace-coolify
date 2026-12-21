# A first feature for a Coolify app of the Webship Workspace, placed in tests/features/ by the testing setup
# (cmd-tools-testing.sh <site>) of an app built with --install --add-users. Every step is one of webship-js or of
# @webship-js/coolify-steps; the accounts come from the users registry of cucumber.js, and nothing a scenario
# makes is left behind.
@site
Feature: The self-hosted PaaS of this site
  As a person who deploys applications
  I want to sign in, see my projects and my server, and deploy from an image
  So that I know the app works before I change it

  Scenario: The administrator signs in and out
    Given I am logged in as "administrator"
    Then I should be logged in as "administrator"
    When I log out
    Then I should not be logged in

  Scenario: A wrong password is refused
    When I try to log in as "member" with a wrong password
    Then the login should be refused with "These credentials do not match our records."

  Scenario: A member sees the projects of the team and their environments
    Given I am logged in as "member"
    When I open "Projects" from the menu
    Then the page should list "Webship"
    When I open the project "Webship"
    Then the page should list "production"
    And the page should list "staging"

  Scenario: The server is ready
    Given I am logged in as "administrator"
    When I open the server "localhost"
    Then the server should be ready

  Scenario: Deploy an application from an image on the project's own server, then remove it
    Given I am logged in as "administrator"
    And there is no resource "webship-test-site" in the environment "staging" of the project "Webship"
    When I add a resource to the environment "staging" of the project "Webship"
    And I choose the "Docker Image" card
    And I fill in "Image name" with "nginx"
    And I fill in "Tag" with "alpine"
    And I press "Create application"
    And I fill in "Name" with "webship-test-site"
    And I save the changes
    And I deploy the resource
    Then the deployment should succeed within 3 minutes
    And the resource status should be "Running"
    When I delete the resource
    Then the page should not list "webship-test-site"
