---
paths:
  - "**/Dockerfile*"
  - "**/*.dockerfile"
---

# Docker

- When a Dockerfile needs a credential at build time, mount it with `RUN --mount=type=secret` under the `# syntax=docker/dockerfile:1` directive, pass it with `--secret` at build time, and delete any temp file that held it in the same `RUN`. Never put a secret in `ARG` or `ENV`, because those persist in image layers and show up in `docker history`.
- When writing a Dockerfile for a runtime image, create a dedicated non-root user with a UID and GID of 1001 or higher before `CMD` or `ENTRYPOINT`, copy files with `--chown`, and verify the user with `id`, because a compromised root process in a container has a wider blast radius. Build stages may run as root. For privileged ports, use port forwarding or capabilities.
