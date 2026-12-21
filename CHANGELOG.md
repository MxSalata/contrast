# Changelog

## 1.0.0

### Since 0.2.0
- Supply Chain Orchestrator's own Scenario Analysis tries both deliveries in snapshots and recommends the same orders as the page.
- The page looks ahead to the next working day.
- Each supplier has a record of its own.
- The page has a menu.
- The two deliveries are compared in one table.
- The README opens with its links, a summary in four labelled lines and the film.
- The install guide, the start and the check carry what real installs on Windows, Fedora, Debian and arm64 showed.
- Slow machines get longer limits: the instance's health check allows 90 minutes, the first start waits 300 seconds for readiness and the check waits 120 seconds for each answer.
- The API gives the order value beside each count.
- A page opened without JavaScript says why it needs it.
- On a short screen every tour card keeps its buttons in view while its words scroll inside the card.

### Images
The same images as 0.2.0, below.

## 0.2.0

### Images
Read on 29 Nov 2026 with `docker buildx imagetools inspect <tag>`. A setting's default is the tag; a release tag pins
each image by the index digest below in `docker-compose.yml`.

| Image | Index digest | Platforms the index lists |
|---|---|---|
| `containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3` | `sha256:b3f81d4a530251b9ed937125599b5f9c1fbde8f9b965b1a9f2098ec1febf6197` | `linux/amd64`, `linux/arm64/v8` |
| `containers.intersystems.com/intersystems/webgateway:2026.1` | `sha256:f0b949c13246812bed49892b48cdbbee255f9a8e5b2e70453a63c847b6f0c578` | `linux/amd64`, `linux/arm64/v8` |
