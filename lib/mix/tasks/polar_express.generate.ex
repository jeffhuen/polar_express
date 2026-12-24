defmodule Mix.Tasks.PolarExpress.Generate do
  @moduledoc """
  Generate Polar API modules from the OpenAPI spec.

      mix polar_express.generate              # Generate all files
      mix polar_express.generate --clean      # Remove old generated files first
      mix polar_express.generate --dry-run    # Preview, without touching any file
      mix polar_express.generate --stats      # Show generation statistics

  Everything is generated, validated and formatted in memory before any file is
  removed or written, so a failing run leaves the existing files intact.
  """

  use Mix.Task

  alias Mix.Tasks.Format
  alias PolarExpress.Generator.EventGenerator
  alias PolarExpress.Generator.OpenAPI
  alias PolarExpress.Generator.Overrides
  alias PolarExpress.Generator.ParamsGenerator
  alias PolarExpress.Generator.RegistryGenerator
  alias PolarExpress.Generator.SchemaGenerator
  alias PolarExpress.Generator.ServiceGenerator

  @shortdoc "Generate Polar API modules from OpenAPI spec"
  @spec_path "priv/openapi/openapi.json"
  @endpoint_coverage_floor 50

  @generators [
    {"Services", ServiceGenerator},
    {"Schemas", SchemaGenerator},
    {"Params", ParamsGenerator},
    {"Registries", RegistryGenerator},
    {"Events", EventGenerator}
  ]

  # Everything under these paths is generator output; --clean removes it.
  @generated_dirs [
    "lib/polar_express/services",
    "lib/polar_express/schemas",
    "lib/polar_express/params",
    "lib/polar_express/events"
  ]

  @generated_files [
    "lib/polar_express/api_version.ex",
    "lib/polar_express/event_types.ex",
    "lib/polar_express/events.ex"
  ]

  @impl Mix.Task
  def run(args) do
    {opts, rest} =
      OptionParser.parse!(args,
        strict: [clean: :boolean, dry_run: :boolean, stats: :boolean],
        aliases: [c: :clean, n: :dry_run, s: :stats]
      )

    if rest != [], do: Mix.raise("Unexpected arguments: #{Enum.join(rest, " ")}")

    clean? = Keyword.get(opts, :clean, false)
    dry_run? = Keyword.get(opts, :dry_run, false)

    unless File.exists?(@spec_path) do
      Mix.raise(
        "OpenAPI spec not found at #{@spec_path}. Ensure Polar OpenAPI spec is available."
      )
    end

    Mix.shell().info("Parsing OpenAPI spec...")
    spec = OpenAPI.parse(@spec_path)
    validate_spec(spec)
    Mix.shell().info("  API version: #{spec.api_version}")
    Mix.shell().info("  Resources: #{length(spec.resources)}")
    Mix.shell().info("  Path specs: #{map_size(spec.path_specs)}")

    groups =
      Enum.map(@generators, fn {label, generator} ->
        Mix.shell().info("Generating #{String.downcase(label)}...")
        {label, generator.generate(spec)}
      end)

    files = Enum.flat_map(groups, fn {_label, files} -> files end)
    validate_no_duplicate_paths(files)
    files = format_files(files)

    if dry_run? do
      Mix.shell().info("\n--- DRY RUN (no files removed or written) ---")
      Enum.each(files, fn {path, _content} -> Mix.shell().info("  #{path}") end)
    else
      if clean? do
        Mix.shell().info("\nCleaning generated directories...")
        clean_generated()
      end

      Mix.shell().info("\nWriting #{length(files)} files...")
      write_files(files)
    end

    if Keyword.get(opts, :stats, false) or not dry_run? do
      Mix.shell().info("\n--- Generation Stats ---")

      Enum.each(groups, fn {label, group} ->
        Mix.shell().info("  #{label}: #{length(group)}")
      end)

      Mix.shell().info("  Total files: #{length(files)}")
    end

    Mix.shell().info("\nDone!")
  end

  defp validate_spec(spec) do
    unless is_binary(spec.api_version) do
      Mix.raise("OpenAPI spec has no info.version")
    end

    validate_endpoint_coverage(spec)
    validate_override_keys(spec)
  end

  defp validate_no_duplicate_paths(all_files) do
    duplicates =
      all_files
      |> Enum.frequencies_by(fn {path, _content} -> path end)
      |> Enum.filter(fn {_path, count} -> count > 1 end)

    if duplicates != [] do
      details =
        duplicates
        |> Enum.map_join("\n", fn {path, count} -> "  #{path} (#{count}x)" end)

      Mix.raise("Duplicate output paths:\n#{details}")
    end
  end

  defp validate_endpoint_coverage(spec) do
    endpoint_count =
      spec.resources
      |> Enum.flat_map(& &1.operations)
      |> Enum.uniq_by(fn op -> {op.http_method, op.path} end)
      |> length()

    if endpoint_count < @endpoint_coverage_floor do
      Mix.raise(
        "Endpoint coverage dropped to #{endpoint_count}, expected >= #{@endpoint_coverage_floor}."
      )
    end
  end

  defp validate_override_keys(spec) do
    endpoints =
      spec.resources
      |> Enum.flat_map(& &1.operations)
      |> Enum.map(fn op -> {to_string(op.http_method), op.path} end)
      |> MapSet.new()

    validate_override_map(Overrides.operation_overrides(), endpoints, "Operation")
    validate_override_map(Overrides.params_overrides(), endpoints, "Params")
  end

  defp validate_override_map(override_map, endpoints, label) do
    Enum.each(override_map, fn {key, _value} ->
      unless MapSet.member?(endpoints, key) do
        Mix.raise("#{label} override references unknown endpoint: #{inspect(key)}")
      end
    end)
  end

  defp clean_generated do
    Enum.each(@generated_dirs, fn dir ->
      if File.exists?(dir) do
        removed = File.rm_rf!(dir)
        Mix.shell().info("  Removed #{dir}/ (#{length(removed)} files)")
      end
    end)

    Enum.each(@generated_files, fn file ->
      if File.exists?(file) do
        File.rm!(file)
        Mix.shell().info("  Removed #{file}")
      end
    end)
  end

  defp write_files(files) do
    Enum.each(files, fn {path, content} ->
      dir = Path.dirname(path)
      File.mkdir_p!(dir)
      File.write!(path, content)
    end)
  end

  # The same formatter `mix format` applies, run in memory: invalid generated
  # code raises here, before anything on disk changes.
  defp format_files(files) do
    files
    |> Task.async_stream(
      fn {path, content} ->
        {formatter, _opts} = Format.formatter_for_file(path)
        {path, formatter.(content)}
      end,
      timeout: :infinity
    )
    |> Enum.map(fn {:ok, file} -> file end)
  end
end
