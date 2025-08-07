terraform {
  backend "s3" {
    bucket         = "odoss-tfstate-dev"
    key            = "state/bootstrap/terraform.tfstate"
    region         = "us-gov-west-1"
    profile        = "odoss-dev"
    dynamodb_table = "odoss-tf-lock-dev"
    encrypt        = true
  }
}

