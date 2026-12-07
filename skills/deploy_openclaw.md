---
id: deploy_openclaw
name: Deploy OpenClaw
description: Self-host the OpenClaw assistant with Docker, from docs to a running container.
version: 1
author: leondgarse
icon: 🦞
color: "#6366F1"
level: intermediate
tags: [ai, devops, docker]
---

# Deploy OpenClaw

A hands-on skill: read the documentation, configure the environment and run the
container. Have a machine with Docker installed.

## Prepare

### Read the documentation

#### Learn
Before deploying anything, read the project's official install guide end to end.
Note three things: the **required environment variables**, the **ports** it exposes
and where it **stores data** (volumes). Those are what most deploys get wrong.

#### Drill: Skim the install guide {reps: 1}
Read the official OpenClaw docs and write down the env vars, ports and volumes it needs.

### Configure the environment

#### Learn
Keep secrets out of your shell history and out of git. Put them in an **`.env` file**
next to your compose file and add `.env` to `.gitignore`.

```bash
# .env
API_KEY=...
```

#### Quiz
Where should API keys for a self-hosted container live?
- [ ] In the Dockerfile
- [ ] Committed in the repo's README
- [x] In an .env file that is git-ignored
> An ignored .env file keeps secrets local and out of images and history.

#### Drill: Write the .env file {reps: 1}
Create `.env` with the variables from the docs and confirm it is git-ignored.

## Deploy

### Run the container

#### Learn
Use **Docker Compose** so the whole setup is one file you can re-run:

```bash
docker compose up -d        # start in the background
docker compose logs -f      # watch the logs
docker compose ps           # check it is healthy
```

#### Drill: Start and verify {reps: 1}
Bring the stack up, watch the logs until it is ready, then open it in a browser or
call its health endpoint.

#### Quiz
The container starts and immediately exits. What do you check first?
- [ ] Reinstall Docker
- [x] The container logs
- [ ] Increase the server's RAM
> `docker compose logs` almost always tells you what's missing, usually an env var.
