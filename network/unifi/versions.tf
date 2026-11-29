terraform {
  required_version = ">= 1.8"

  required_providers {
    unifi = {
      source  = "ubiquiti-community/unifi"
      version = "~> 0.65"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }

  # State lives in a private Cloudflare R2 bucket, locked with a lockfile and
  # AES-GCM encrypted client-side, so R2 only ever sees ciphertext. R2 keys
  # (AWS_ACCESS_KEY_ID/AWS_SECRET_ACCESS_KEY) and the passphrase come from
  # secrets.sops.yaml.
  backend "s3" {
    bucket = "homelab-tfstate"
    key    = "network/unifi/terraform.tfstate"
    region = "auto"
    endpoints = {
      s3 = "https://6351819462b1373a70d183cc33b437b7.r2.cloudflarestorage.com"
    }
    use_lockfile                = true
    use_path_style              = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }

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
