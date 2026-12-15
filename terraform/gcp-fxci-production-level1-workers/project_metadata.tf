resource "google_compute_project_metadata" "level1_workers" {
  metadata = {
    enable-oslogin = "TRUE"
    # keep serial console output (start-worker / generic-worker logs) in
    # Cloud Logging after worker-manager deletes the instance (RELOPS-2715)
    serial-port-logging-enable = "TRUE"
    ssh-keys                   = trimspace(file("${path.module}/ssh-keys.txt"))
  }
  project = "fxci-production-level1-workers"
}
