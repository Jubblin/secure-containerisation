# The actions runner chain: base -> node -> playwright. By default an upper image
# builds its lower ones from source; CI overrides the context on push to use the
# image already pushed for the same commit.
target "actions-runner-base" {
  context    = "builds/actions-runner-base"
  dockerfile = "Containerfile"
  tags       = ["actions-runner-base"]
}

target "actions-runner-node" {
  context    = "builds/actions-runner-node"
  dockerfile = "Containerfile"
  contexts   = { "actions-runner-base:local" = "target:actions-runner-base" }
  tags       = ["actions-runner-node"]
}

target "base-actions-runner" {
  context    = "builds/base-actions-runner"
  dockerfile = "Containerfile"
  contexts   = { "actions-runner-node:local" = "target:actions-runner-node" }
  tags       = ["base-actions-runner"]
}
