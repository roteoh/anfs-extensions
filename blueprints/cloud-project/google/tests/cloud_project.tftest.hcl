# roteoh/cloud-project's google contract suite: a mock provider, so nothing reaches Google and no
# credential is read (pim-blueprints: mise x opentofu@1.13.9 -- tofu init, then tofu test).

mock_provider "google" {
  mock_resource "google_project" {
    defaults = { number = "123456789012" }
  }
}

run "project_and_apis" {
  command = plan
  variables {
    name   = "Example Workspace"
    id     = "example-workspace"
    org_id = "111111111111"
    apis   = ["sheets.googleapis.com", "drive.googleapis.com"]
    labels = { purpose = "workspace" }
  }
  assert {
    condition     = google_project.this.project_id == "example-workspace"
    error_message = "the project id given"
  }
  assert {
    condition     = google_project.this.deletion_policy == "PREVENT"
    error_message = "the project refuses deletion"
  }
  assert {
    condition     = google_project.this.auto_create_network == false
    error_message = "no default network"
  }
  assert {
    condition     = length(google_project_service.apis) == 2
    error_message = "one service per API"
  }
  assert {
    condition     = alltrue([for s in google_project_service.apis : s.disable_on_destroy == false])
    error_message = "an API is never turned off by removing it"
  }
}

run "outputs" {
  command = apply
  variables {
    name = "Example Workspace"
    id   = "example-workspace"
    apis = ["sheets.googleapis.com", "drive.googleapis.com"]
  }
  assert {
    condition     = output.project_id == "example-workspace"
    error_message = "project_id is the id"
  }
  assert {
    condition     = output.project_number == "123456789012"
    error_message = "project_number is the project's number"
  }
  assert {
    condition     = output.apis == tolist(["drive.googleapis.com", "sheets.googleapis.com"])
    error_message = "apis, sorted"
  }
}

run "no_apis_by_default" {
  command = plan
  variables {
    name = "Example"
    id   = "example-project"
  }
  assert {
    condition     = length(google_project_service.apis) == 0
    error_message = "none, the default"
  }
}

run "bad_id_refused" {
  command = plan
  variables {
    name = "Example"
    id   = "Bad_ID"
  }
  expect_failures = [var.id]
}
