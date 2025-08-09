# Laputa

Save/backup your Mastodon/Pleroma/Fediverse statuses into a single SQLite
database.

List of all third-party libraries used by this software can be viewed
[here](./thirdparty/README.md).

## Supported Services

- [Mastodon](https://joinmastodon.org)
- [Pleroma](https://pleroma.social)
- [Akkoma](https://akkoma.social)

## Usage

```sh
$ laputa --help
$ laputa username@mastodon.site
```

## Building

### Prerequisite

- [Zig](https://ziglang.org) `v0.14.1`

### Compiling

```sh
$ zig build install -Doptimize=ReleaseSafe
```
