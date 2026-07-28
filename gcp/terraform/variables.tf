resource "random_id" "database_server_name_suffix" {
  byte_length = 4
  keepers = {
    db_generation_number = var.db_generation_number
  }
}

locals {

  database_server_name_prefix = "psql-metaflow-${terraform.workspace}"
  database_server_name        = "${local.database_server_name_prefix}-${random_id.database_server_name_suffix.hex}"
  kubernetes_cluster_name     = "gke-metaflow-${terraform.workspace}"
  region                      = "us-central1"
  zone                        = "us-central1-b"

  gke_region                  = "us-central1"
  gke_zone                    = "us-central1-b"
  gpu_type                    = "nvidia-l4"
  gpu_machine_type            = "g2-standard-12"
  gpu_driver_version          = "LATEST"

  a100_gpu_type               = "nvidia-tesla-a100"
  a100_machine_type           = "a2-highgpu-1g"

  g4_gpu_type                 = "nvidia-rtx-pro-6000"

  storage_bucket_name           = "storage-${var.org_prefix}-${var.project}-metaflow-${terraform.workspace}"
  artifact_repo_name            = "artifact-${var.org_prefix}-${var.project}-metaflow-${terraform.workspace}"
  metaflow_datastore_sysroot_gs = "gs://${local.storage_bucket_name}/tf-full-stack-sysroot"

  airflow_logs_bucket_path = "gs://${local.storage_bucket_name}/airflow/logs"

  metaflow_ui_static_service_image = "public.ecr.aws/outerbounds/metaflow_ui:v1.1.4"
  # metaflow_ui_backend_service_image = "public.ecr.aws/outerbounds/metaflow_metadata_service:2.3.3"
  metaflow_ui_backend_service_image = "jackieob/metadata_service:gcp.rc1"
  metadata_service_image            = "public.ecr.aws/outerbounds/metaflow_metadata_service:2.3.3"
  # TODO gsa-metaflow-workload-id-<workspace>
  metaflow_workload_identity_gsa_name = "gsa-metaflow-${terraform.workspace}"

  metaflow_workload_identity_ksa_name = "ksa-metaflow"
  service_account_key_file            = "${path.root}/metaflow_gsa_key_${terraform.workspace}.json"

  airflow_version       = "2.5.0"
  airflow_frenet_secret = "myverysecretvalue"
}

variable "project" {
  type = string
}

variable "org_prefix" {
  type = string
}

variable "db_generation_number" {
  type    = number
  default = 0
}

variable "deploy_argo" {
  type    = bool
  default = true
}

variable "deploy_airflow" {
  type    = bool
  default = false
}