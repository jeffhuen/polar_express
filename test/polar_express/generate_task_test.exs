defmodule Mix.Tasks.PolarExpress.GenerateTest do
  # Changes the working directory and the Mix shell, which are global.
  use ExUnit.Case, async: false

  alias Mix.Tasks.PolarExpress.Generate

  @moduletag :tmp_dir

  @existing ["lib/polar_express/services/existing_service.ex", "lib/polar_express/events.ex"]

  setup %{tmp_dir: tmp_dir} do
    spec = File.read!("priv/openapi/openapi.json")
    shell = Mix.shell()
    Mix.shell(Mix.Shell.Quiet)
    on_exit(fn -> Mix.shell(shell) end)

    for path <- @existing do
      file = Path.join(tmp_dir, path)
      File.mkdir_p!(Path.dirname(file))
      File.write!(file, "# existing\n")
    end

    File.mkdir_p!(Path.join(tmp_dir, "priv/openapi"))
    %{spec: spec}
  end

  defp run(tmp_dir, spec, args) do
    File.write!(Path.join(tmp_dir, "priv/openapi/openapi.json"), spec)
    File.cd!(tmp_dir, fn -> Generate.run(args) end)
  end

  defp lib_files(tmp_dir) do
    for file <- Path.wildcard(Path.join(tmp_dir, "lib/**/*.ex")), into: %{} do
      {Path.relative_to(file, tmp_dir), File.read!(file)}
    end
  end

  test "--clean --dry-run neither removes nor writes files", %{tmp_dir: tmp_dir, spec: spec} do
    before = lib_files(tmp_dir)

    run(tmp_dir, spec, ["--clean", "--dry-run"])

    assert lib_files(tmp_dir) == before
  end

  test "an unusable spec leaves existing files intact under --clean", %{tmp_dir: tmp_dir} do
    before = lib_files(tmp_dir)

    assert_raise Mix.Error, fn -> run(tmp_dir, "{}", ["--clean"]) end

    assert lib_files(tmp_dir) == before
  end

  test "a mistyped option or a stray argument is rejected", %{tmp_dir: tmp_dir, spec: spec} do
    before = lib_files(tmp_dir)

    assert_raise OptionParser.ParseError, fn -> run(tmp_dir, spec, ["--clean", "--dry-rnu"]) end
    assert_raise Mix.Error, fn -> run(tmp_dir, spec, ["--clean", "dry-run"]) end

    assert lib_files(tmp_dir) == before
  end
end
