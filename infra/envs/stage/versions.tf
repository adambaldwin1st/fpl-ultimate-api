terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket       = "adambaldwin-tfstate-274747834986"
    key          = "fpl-ultimate/stage/terraform.tfstate"
    region       = "us-east-2"
    use_lockfile = true
    encrypt      = true
  }
}

provider "aws" {
  region = "us-east-2"

  default_tags {
    tags = {
      project     = "fpl-ultimate"
      environment = "stage"
      managed_by  = "terraform"
    }
  }
}
