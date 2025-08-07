terraform {
  backend "s3" {
    bucket         = "odoss-tfstate-dev"
    key            = "env/odoss-dev/terraform.tfstate"
    region         = "us-gov-west-1"
    encrypt        = true
    use_lockfile   = true
    profile = "odoss-dev"
  }
}

