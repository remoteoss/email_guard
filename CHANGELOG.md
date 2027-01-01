# Changelog

# 1.3.3
- Updated the domain lists from their sources: disposable -4 +0, free -6 +51.

# 1.3.2
- Updated the domain lists from their sources: disposable -0 +5, free -189 +1.

# 1.3.1
- Updated the domain lists from their sources: disposable -0 +0, free -0 +188.

# 1.3.0
- The lists update every month from their sources: a GitHub Action opens a pull request, and merging it releases a new version. See "Updating the lists" in the README.
- Updated the disposable list from mailchecker: 93 domains removed, 24,195 added.
- The free list now comes from microlink's free email domains and the 1.2.3 list: 354 domains removed (company domains, domains that cannot receive email, and domains now on the disposable list), 290 added.
- The lists recompile when their files change.

# 1.2.2. (2022-08-29)
- Removed easypost.com from free list of domains, added hey.com

# 1.2.1 (2021-12-15)
- Removed tornbanner.com from disposable list of domains.

# 1.2.0 (2020-12-06)
- Significantly faster compile times.

# 1.1.3 (2020-03-24)
- Use [Mailchecker](https://github.com/FGRibreau/mailchecker)'s disposable email list

# 1.1.2 (2018-04-18)
- Remove `google.com` from `FreeList` (internal domain for Google employees only).

# 1.1.1 (2018-04-18)
- Fix regression where domains in `DisposableList` were included in `FreeList` (which is reserved for regular free email service providers like GMail, Yahoo, etc).

# 1.1.0 (2018-04-18)
- __BREAKING__: `EmailGuard.check/2` function returns `{:error, module}` instead of `{:error, String.t()}`, so if you're using `DisposableList`, you will now get `{:error, EmailGuard.DisposableList}` instead of `{:error, "EmailGuard.DisposableList"}`.
- Significant performance improvements when searching the list of domains ([@idi-ot](https://github.com/idi-ot)).

# 1.0.1 (2018-04-17)
- Documentation fixes, re-published to update Hexdocs.

# 1.0.0 (2018-04-16)
- First version.
