terraform {
  backend "s3" {
    bucket       = "manoj-eks-tfstate-test"
    key          = "eks/terraform.tfstate"
    region       = "us-east-1"
    use_lockfile = true
  }
}
