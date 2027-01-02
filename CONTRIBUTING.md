# Contributing

- Commit messages follow Conventional Commits: `feat:`, `fix:`, `docs:`,
  `ci:`, `chore:`.
- Scripts must pass `bash -n` and ShellCheck.
- Run `python3 -m unittest discover -s tests` before pushing.
- Update the README in the same change as the behaviour it describes.
- Do not edit `config/` by hand; it is copied from `/etc/portage`.
- Review Dependabot pull requests before merging; lint does not test
  the build.
- Never commit passwords, tokens or private keys.
