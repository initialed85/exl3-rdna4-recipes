# The published image container/run.sh serves with, pinned by digest so that updating the recipe also updates the image.
# Sourced by container/run.sh and .github/workflows/checks.yml, which fails when IMAGE_COMMIT no longer matches the
# files the image is built from. To move it: container/README.md, "Publishing an image".
IMAGE_REPO=ghcr.io/initialed85/exl3-rdna4
IMAGE_DIGEST=sha256:8ea0a57877c69f71dff5e9b793f57c31e0171b6f473edd3ac77302751dba7602
IMAGE_COMMIT=96128135eb613a1a2a72b82f146642b400cfe6dd   # the recipe commit it was built from
