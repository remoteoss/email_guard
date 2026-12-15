defmodule EmailGuard.ListsTest do
  use ExUnit.Case, async: true

  defp read(path) do
    :email_guard
    |> :code.priv_dir()
    |> Path.join(path)
    |> File.read!()
    |> String.split("\n")
    |> Enum.map(&(&1 |> String.replace(~r/#.*/, "") |> String.trim()))
    |> Enum.reject(&(&1 == ""))
  end

  test "no domain is on both lists" do
    free = MapSet.new(read("free_list.txt"))
    disposable = MapSet.new(read("disposable_list.txt"))

    assert MapSet.intersection(free, disposable) == MapSet.new()
  end

  test "domains that are not email providers are on neither list" do
    for domain <- read("sources/not_email_providers.txt") do
      assert EmailGuard.check(domain, [EmailGuard.DisposableList, EmailGuard.FreeList]) == :ok,
             "#{domain} is in sources/not_email_providers.txt but is on a list"
    end
  end
end
