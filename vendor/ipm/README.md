# IPM installer

`zpm-0.10.10.xml` is the installer of the InterSystems Package Manager (IPM) 0.10.10, unchanged from its release:
https://github.com/intersystems/ipm/releases/tag/v0.10.10 (MIT licence).

Its SHA-256 is pinned in `zpm-0.10.10.xml.sha256`, one line in `sha256sum` form. That file is the only place the value
is kept. The first start checks the installer against it before loading it, and loads nothing on a mismatch.

To check it by hand, from this folder:

```
sha256sum -c zpm-0.10.10.xml.sha256
```
