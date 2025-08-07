module "networking" {
  source            = "../../modules/networking"
  vpc_cidr_block    = "10.10.0.0/16"
  environment       = var.environment
  availability_zones = ["us-gov-west-1a", "us-gov-west-1b"]
}

module "ecs_cluster" {
  source      = "../../modules/ecs/cluster"
  environment = var.environment
}

module "jupyter_service" {
  source             = "../../modules/ecs/jupyter_service"
  vpc_id             = module.networking.vpc_id
  ecs_cluster_id     = module.ecs_cluster.ecs_cluster_id
  private_subnet_ids = module.networking.private_subnet_ids
  public_subnet_ids  = module.networking.public_subnet_ids
  region              = data.aws_region.current.name
  tags               = local.tags
}



