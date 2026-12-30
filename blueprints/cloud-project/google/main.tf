# roteoh/cloud-project on Google Cloud: a project under an organisation, its APIs, its labels.
# No provider block, backend or credentials: pim's root module configures the provider from the
# target (roteoh/google: org_id in its inputs).
#
# Import ids (a deployment's imports:):
#   google_project.this                     <project id>
#   google_project_service.apis["<service>"] <project id>/<service>

terraform {
  required_providers {
    google = { source = "hashicorp/google", version = "~> 7.0" }
  }
}

variable "name" {
  type = string
}

variable "id" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.id))
    error_message = "A project id is 6 to 30 lowercase letters, digits or hyphens, starting with a letter."
  }
}

variable "apis" {
  type    = list(string)
  default = []
}

variable "labels" {
  type    = map(string)
  default = {}
}

# extras (google's own): the organisation (the target gives it), and billing, which the
# Workspace APIs do not need
variable "org_id" {
  type    = string
  default = null
}

variable "billing_account" {
  type    = string
  default = null
}

resource "google_project" "this" {
  name                = var.name
  project_id          = var.id
  org_id              = var.org_id
  billing_account     = var.billing_account
  labels              = var.labels
  auto_create_network = false
  # destroy is refused by the provider too: the OAuth client and every consent live here
  deletion_policy = "PREVENT"
}

resource "google_project_service" "apis" {
  for_each = toset(var.apis)
  project  = google_project.this.project_id
  service  = each.value
  # turning an API off by removing it from the list would break every client that uses it
  disable_on_destroy = false
}

output "project_id" {
  value = google_project.this.project_id
}

output "project_number" {
  value = google_project.this.number
}

output "apis" {
  value = sort([for s in google_project_service.apis : s.service])
}
