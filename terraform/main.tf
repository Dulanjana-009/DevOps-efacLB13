terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "4.7.0"
    }
  }
}

provider "docker" {
  host = "unix:///run/user/1001/docker.sock"
}

resource "docker_network" "library_network" {
  name   = "libraryms-cd-network"
  driver = "bridge"
}

resource "docker_volume" "mongo_data" {
  name = "libraryms-cd-mongo-data"

  lifecycle {
    prevent_destroy = true
  }
}

output "network_name" {
  value = docker_network.library_network.name
}

output "volume_name" {
  value = docker_volume.mongo_data.name
}
