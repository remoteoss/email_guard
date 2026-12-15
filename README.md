# EmailGuard [![hex.pm](https://img.shields.io/hexpm/v/email_guard.svg?style=flat-square)](https://hex.pm/packages/email_guard) [![hexdocs.pm](https://img.shields.io/badge/docs-latest-green.svg?style=flat-square)](https://hexdocs.pm/email_guard)

Elixir library for detecting disposable (burner) or personal email addresses.

Focused on **performance** and features the **largest** database of domains availble.

Comes with two lists out of the box:

* `DisposableList` - based on [mailchecker's list](https://github.com/FGRibreau/mailchecker), about **57,700 domains**;
* `FreeList` - based on [microlink's free email domains](https://github.com/microlinkhq/free-email-domains) and the 1.2.3 list, excluding domains in `DisposableList`, about **4,900 domains**.

The lists update every month: see [Updating the lists](#updating-the-lists).

You can also plug your own dataset by implementing the `EmailGuard.List` behaviour ✌️

## Installation

Add to your `mix.exs`:

```elixir
def deps do
  [
    {:email_guard, "~> 1.0"}
  ]
end
```

If you're not using [application inference](https://elixir-lang.org/blog/2017/01/05/elixir-v1-4-0-released/#application-inference), then add `:email_guard` to your `applications` list.

## Usage

Checks if given email or domain is present in email lists:

```elixir
iex> EmailGuard.check("svilen@gmail.com")
:ok

iex> EmailGuard.check("gmail.com")
:ok
```

By default it will check against `EmailGuard.DisposableList`:

```elixir
iex> EmailGuard.check("svilen@mailinator.com")
{:error, EmailGuard.DisposableList}
```

You can specify the email list modules, e.g. including the provided one
for free email service providers:

```elixir
iex> lists = [EmailGuard.DisposableList, EmailGuard.FreeList]
[EmailGuard.DisposableList, EmailGuard.FreeList]

iex> EmailGuard.check("svilen@gmail.com", lists)
{:error, EmailGuard.FreeList}
```

To provide your own custom list see the `EmailGuard.List` behaviour.

Note that `EmailGuard` expects a valid email address or domain as input.

## Updating the lists

The `Update domain lists` GitHub Action runs on the 1st of each month. It rebuilds both lists with
`scripts/update_lists.sh`. When they changed, it opens a pull request on the `update-domain-lists`
branch (or updates the open one) with the next patch version. A person reviews it and merges it.
The merge tags the version and creates a GitHub Release that lists the removed and added domains.

The free list follows microlink: a domain leaves it when microlink marks it as a company domain
(its allowlist) or as unable to receive email (its inactive list). Old domains from the 1.2.3 list
that microlink never had stay on the free list.

The sources can disagree: mailchecker calls a few domains disposable that microlink's allowlist
calls neither free nor disposable. They stay on the disposable list, and the pull request lists
them so a person can move each real company to `not_email_providers.txt`.

The files in `priv/sources/` let a person override the sources:

* `not_email_providers.txt` - domains that are on neither list;
* `extra_disposable.txt` - domains that stay on the disposable list;
* `free_list_base.txt` - the 1.2.3 free list, kept as a source.

To try an update locally (needs `curl` and `jq`):

```sh
scripts/update_lists.sh
mix test
```

## Benchmark

```sh
MIX_ENV=bench mix run bench/check_bench.exs
```


## License

See LICENSE file.
