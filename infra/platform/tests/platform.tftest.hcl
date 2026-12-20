mock_provider "aws" {
  mock_data "aws_eks_addon_version" {
    defaults = { version = "v1.0.0-eksbuild.1" }
  }
}
override_data {
  target = data.aws_availability_zones.available
  values = { names = ["ap-south-1a", "ap-south-1b"] }
}
run "platform_contract" {
  command = plan
  variables {
    aws_account_id  = "123456789012"
    instructor_cidr = "203.0.113.10/32"
    ci_public_cidr  = "203.0.113.11/32"
  }
  assert {
    condition     = length(aws_subnet.private) == 2 && length(aws_subnet.public) == 2
    error_message = "The class requires public and private subnets across two AZs."
  }
  assert {
    condition     = aws_ecr_repository.app.image_tag_mutability == "IMMUTABLE"
    error_message = "Release tags must not be overwritten."
  }
  assert {
    condition     = aws_eks_cluster.main.access_config[0].authentication_mode == "API" && !aws_eks_cluster.main.access_config[0].bootstrap_cluster_creator_admin_permissions
    error_message = "Use explicit EKS access entries."
  }
  assert {
    condition     = aws_eks_access_policy_association.app.access_scope[0].type == "namespace" && contains(aws_eks_access_policy_association.app.access_scope[0].namespaces, "cloudcart")
    error_message = "App release access must remain scoped to the app namespace."
  }
  assert {
    condition     = aws_eks_node_group.main.scaling_config[0].desired_size == 2 && aws_eks_cluster.main.vpc_config[0].endpoint_private_access
    error_message = "Keep two workers and the private API path for nodes."
  }
}
