# Contributing

- Commit messages follow Conventional Commits: `feat:`, `fix:`, `docs:`,
  `ci:`, `chore:`.
- Scripts must pass `bash -n` and ShellCheck.
- Do not edit `config/` by hand; it is copied from `/etc/portage`.
- Review Dependabot pull requests before merging; lint does not test
  the build.
- Never commit passwords, tokens or private keys.
