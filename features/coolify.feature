Feature: The Coolify plugin on the dashboard
  Once the plugin is activated and installed, the sites folders offer the Coolify builder, each
  AI folder lists the items of its kind the plugin ships, and the Plugins page lists the plugin
  with its steps.

  # Settings lists every plugin that was added; the package and what the plugin ships are on its own page.
  Scenario: Settings lists the plugin, and its own page names its package and what it ships
    Given I am on "/settings"
     Then I should see "Coolify"
     When I go to "/settings/plugin/coolify"
     Then I should see "@webship.co/workspace-coolify"
      And I should see "cmd-coolify-project.sh"
      And I should see "coolify-site-builder"

  Scenario: A sites folder offers the Coolify builder
    Given I am on "/dev"
     Then "option[value='cmd-coolify-project.sh']" should be attached

  # The AI folders are searched by name: with every plugin on, a folder lists more than one page of items.
  Scenario: The AI Agents folder lists the agents the plugin ships
    Given I am on "/ai-agents?q=coolify-"
     Then I should see "coolify-site-builder"
      And I should see "coolify-tester"

  Scenario: The AI Skills folder lists the skill the plugin ships
    Given I am on "/ai-skills?q=coolify-scenarios"
     Then I should see "coolify-scenarios"

  Scenario: The AI Commands folder lists the command the plugin ships
    Given I am on "/ai-commands?q=coolify-test"
     Then I should see "coolify-test"

  Scenario: The AI Prompts folder lists the prompts the plugin ships
    Given I am on "/ai-prompts?q=coolify-"
     Then I should see "coolify-build-and-test"
      And I should see "coolify-scenarios-for-an-area"
