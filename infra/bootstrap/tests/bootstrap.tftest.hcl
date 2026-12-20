mock_provider "aws" {}
override_data {
  target = data.aws_availability_zones.available
  values = { names = ["ap-south-1a", "ap-south-1b"] }
}
override_data {
  target = data.aws_ssm_parameter.ami
  values = { value = "ami-0123456789abcdef0" }
}
run "bootstrap_contract" {
  command = plan
  variables {
    aws_account_id  = "123456789012"
    repository_url  = "https://github.com/example/cloudcart.git"
    instructor_cidr = "203.0.113.10/32"
  }
  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "State versioning must be enabled."
  }
  assert {
    condition     = length(aws_security_group.ci.ingress) == 0
    error_message = "Jenkins must not expose public inbound ports."
  }
  assert {
    condition     = aws_instance.ci[0].metadata_options[0].http_tokens == "required" && aws_instance.ci[0].metadata_options[0].http_put_response_hop_limit == 1
    error_message = "The CI host requires IMDSv2 with one metadata hop."
  }
}
