terraform {
  required_version = ">= 1.8"

  required_providers {
    unifi = {
      source  = "ubiquiti-community/unifi"
      version = "~> 0.65"
    }
  }

  # State is AES-GCM encrypted and committed to git, so any device with the age
  # key can run plan/apply. The passphrase comes from secrets.sops.yaml.
  # ponytail: git-committed state has no locking; move to an S3/HTTP backend if
  # more than one person or CI ever applies.
  encryption {
    key_provider "pbkdf2" "state" {
      passphrase = var.state_passphrase
    }
    method "aes_gcm" "state" {
      keys = key_provider.pbkdf2.state
    }
    state {
      method   = method.aes_gcm.state
      enforced = true
    }
    plan {
      method   = method.aes_gcm.state
      enforced = true
    }
  }
}

variable "state_passphrase" {
  type      = string
  sensitive = true
}

# Auth via UNIFI_API_KEY, injected by `sops exec-env` (see README.md).
provider "unifi" {
  api_url = "https://192.168.1.1"
  # ponytail: console uses a self-signed cert; pin a real cert and drop this if one is installed.
  allow_insecure = true
}
