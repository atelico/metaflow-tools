resource "google_service_account" "metaflow_kubernetes_control_plane_service_account" {
  provider = google-beta
  # TODO fix names (e.g. gsa would be nice)
  # gsa-metaflow-k8s-ctrl-<workspace>
  account_id   = "sa-mf-k8s-${terraform.workspace}"
  display_name = "Service Account for Kubernetes Control Plane (${terraform.workspace})"
}

resource "google_project_iam_member" "control_plane_can_pull_from_artifact_registry" {
  provider = google-beta
  project  = var.project
  role     = "roles/artifactregistry.reader"
  member   = "serviceAccount:${google_service_account.metaflow_kubernetes_control_plane_service_account.email}"
  depends_on = [google_artifact_registry_repository.metaflow_docker_repo]
}

resource "google_project_organization_policy" "allow_external_ip" {
  project    = var.project
  constraint = "constraints/compute.vmExternalIpAccess"
  list_policy {
    allow {
      all = true
    }
  }
}

resource "google_container_cluster" "metaflow_kubernetes" {
  provider = google-beta
  name               = var.kubernetes_cluster_name
  initial_node_count = 1
  location = var.gke_zone
  workload_identity_config {
    workload_pool = "${var.project}.svc.id.goog"
  }

  lifecycle {
    ignore_changes = [
      node_config[0].kubelet_config,
      node_config[0].resource_labels
    ]
  }

  node_config {
    # Google recommends custom service accounts that have cloud-platform scope and permissions granted via IAM Roles.
    service_account = google_service_account.metaflow_kubernetes_control_plane_service_account.email
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }
  cluster_autoscaling {
    enabled = true
    resource_limits {
      resource_type = "cpu"
      minimum = 0
      maximum = 2000
    }
    resource_limits {
      resource_type = "memory"
      minimum = 0
      maximum = 10000
    }
    resource_limits {
      resource_type = "nvidia-l4"
      minimum = 0
      maximum = 40
    }
    resource_limits {
      resource_type = "nvidia-rtx-pro-6000"
      minimum = 0
      maximum = 32
    }
    resource_limits {
      resource_type = "nvidia-tesla-a100"
      minimum = 0
      maximum = 48
    }
  }
  network = google_compute_network.metaflow_compute_network.name
  subnetwork = google_compute_subnetwork.metaflow_subnet_for_kubernetes.name
  networking_mode = "VPC_NATIVE"
  # empty block is required
  ip_allocation_policy {}
}


locals {
  l4_pools = {
    "1" = { machine_type = "g2-standard-12", gpu_count = 1 }
    "4" = { machine_type = "g2-standard-48", gpu_count = 4 }
    "8" = { machine_type = "g2-standard-96", gpu_count = 8 }
  }
}

resource "google_container_node_pool" "l4_gpu_pools" {
  for_each   = local.l4_pools
  provider   = google-beta
  name       = "l4-${each.key}gpu-pool"
  location   = var.gke_zone
  cluster    = google_container_cluster.metaflow_kubernetes.name
  initial_node_count = 0

  lifecycle {
    ignore_changes = [
      autoscaling[0].location_policy,
      node_config[0].kubelet_config,
      node_config[0].resource_labels
    ]
  }

  autoscaling {
    total_min_node_count = 0
    total_max_node_count = 3
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    service_account = google_service_account.metaflow_kubernetes_control_plane_service_account.email
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
    workload_metadata_config {
      mode = "GKE_METADATA"
    }
    metadata = {
      disable-legacy-endpoints = "true"
    }
    guest_accelerator {
      type  = var.gpu_type
      count = each.value.gpu_count
    }
    image_type   = "COS_CONTAINERD"
    machine_type = each.value.machine_type
    disk_size_gb = 100
    disk_type    = "pd-standard"
    spot         = true
  }
}

locals {
  a100_pools = {
    "1" = { machine_type = "a2-highgpu-1g", gpu_count = 1 }
    "2" = { machine_type = "a2-highgpu-2g", gpu_count = 2 }
    "4" = { machine_type = "a2-highgpu-4g", gpu_count = 4 }
    "8" = { machine_type = "a2-highgpu-8g", gpu_count = 8 }
  }
}

resource "google_container_node_pool" "a100_gpu_pools" {
  for_each   = local.a100_pools
  provider   = google-beta
  name       = "a100-${each.key}gpu-pool"
  location   = var.gke_zone
  cluster    = google_container_cluster.metaflow_kubernetes.name
  initial_node_count = 0

  lifecycle {
    ignore_changes = [
      autoscaling[0].location_policy,
      node_config[0].kubelet_config,
      node_config[0].resource_labels
    ]
  }

  autoscaling {
    total_min_node_count = 0
    total_max_node_count = 3
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    service_account = google_service_account.metaflow_kubernetes_control_plane_service_account.email
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
    workload_metadata_config {
      mode = "GKE_METADATA"
    }
    metadata = {
      disable-legacy-endpoints = "true"
    }
    guest_accelerator {
      type  = var.a100_gpu_type
      count = each.value.gpu_count
    }
    image_type   = "COS_CONTAINERD"
    machine_type = each.value.machine_type
    disk_size_gb = 200
    disk_type    = "pd-ssd"
    spot         = true
  }
}

locals {
  g4_pools = {
    "1" = { machine_type = "g4-standard-48", gpu_count = 1 }
    "2" = { machine_type = "g4-standard-96", gpu_count = 2 }
    "4" = { machine_type = "g4-standard-192", gpu_count = 4 }
  }
}

resource "google_container_node_pool" "g4_gpu_pools" {
  for_each   = local.g4_pools
  provider   = google-beta
  name       = "g4-${each.key}gpu-pool"
  location   = var.gke_zone
  cluster    = google_container_cluster.metaflow_kubernetes.name
  initial_node_count = 0

  lifecycle {
    ignore_changes = [
      autoscaling[0].location_policy,
      node_config[0].kubelet_config,
      node_config[0].resource_labels
    ]
  }

  autoscaling {
    total_min_node_count = 0
    total_max_node_count = 3
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    service_account = google_service_account.metaflow_kubernetes_control_plane_service_account.email
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]
    workload_metadata_config {
      mode = "GKE_METADATA"
    }
    metadata = {
      disable-legacy-endpoints = "true"
    }
    guest_accelerator {
      type  = var.g4_gpu_type
      count = each.value.gpu_count
    }
    image_type   = "COS_CONTAINERD"
    machine_type = each.value.machine_type
    disk_size_gb = 200
    disk_type    = "hyperdisk-balanced"
    spot         = true
  }
}