defmodule Ligretthol.UUIDTest do
  use ExUnit.Case, async: true

  @uuid4_regex ~r/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/

  test "uuid4/0 returns a canonical lowercase v4 UUID" do
    assert Ligretthol.UUID.uuid4() =~ @uuid4_regex
  end

  test "uuid4/0 generates unique values" do
    uuids = for _ <- 1..1000, do: Ligretthol.UUID.uuid4()
    assert length(Enum.uniq(uuids)) == 1000
  end
end
