# After the first apply, copy to backend.tf. State then moves from this Mac to the bucket.
# The key is outside foundations/, so the deploy role cannot read or write this state.
terraform {
  backend "s3" {
    key          = "bootstrap/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}
