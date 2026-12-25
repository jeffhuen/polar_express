defmodule PolarExpress.Generator.OpenAPI do
  @moduledoc false

  @http_methods %{
    "delete" => :delete,
    "get" => :get,
    "patch" => :patch,
    "post" => :post,
    "put" => :put
  }

  @json "application/json"
  @form "application/x-www-form-urlencoded"

  @typedoc """
  What an operation's JSON success response deserializes into. Names are
  component schema names; `:list` carries the item schema of a paginated list.
  """
  @type response_shape ::
          nil
          | {:schema | :list | :array, String.t()}
          | {:discriminated, String.t(), %{String.t() => String.t()}}
          | {:variants, [String.t()]}

  @doc """
  Parse the Polar OpenAPI spec into a normalized structure.

  Returns:
    %{
      api_version: String.t(),
      resources: [resource()],
      path_specs: %{String.t() => path_spec()},
      event_types: %{String.t() => event_type_schema()}
    }
  """
  def parse(spec_path \\ "priv/openapi/openapi.json") do
    raw = File.read!(spec_path) |> RustyJson.decode!()

    schemas = raw["components"]["schemas"] || %{}
    paths = raw["paths"] || %{}

    schema_index = build_schema_index(schemas)

    resources =
      paths
      |> extract_polar_resources(raw["security"], schema_index)
      |> Enum.sort_by(&{&1.class_name, &1.package})

    path_specs = parse_paths(paths)
    webhook_data_schemas = parse_webhook_data_schemas(raw)
    event_types = parse_event_types(raw, webhook_data_schemas)

    resource_docs =
      Map.new(resources, fn r ->
        {{r.package, r.class_name}, %{title: r.title, description: r.description}}
      end)

    %{
      api_version: get_in(raw, ["info", "version"]),
      resources: resources,
      path_specs: path_specs,
      event_types: event_types,
      resource_docs: resource_docs,
      schema_index: schema_index
    }
  end

  # -- Polar Resource Extraction from Paths ----------------------------------
  # Build resources from OpenAPI operations grouped by tags.
  # Each primary tag becomes a service class.

  defp extract_polar_resources(paths, global_security, schema_index) do
    # Collect all operations grouped by their primary tag
    operations_by_tag =
      paths
      |> Enum.flat_map(fn {path, methods} ->
        methods
        |> Enum.filter(fn {method, _} -> Map.has_key?(@http_methods, method) end)
        |> Enum.map(fn {method, spec} ->
          %{
            path: path,
            method: Map.fetch!(@http_methods, method),
            summary: spec["summary"],
            primary_tag: List.first(spec["tags"] || [], "default"),
            # An operation without its own `security` inherits the global one.
            spec: Map.put_new(spec, "security", global_security)
          }
        end)
      end)
      |> Enum.group_by(& &1.primary_tag)

    # Split customer_portal into sub-services by path segment
    {portal_ops, regular_tags} = Map.pop(operations_by_tag, "customer_portal", [])

    regular_resources =
      Enum.map(regular_tags, fn {tag, tag_ops} ->
        build_tag_resource(tag, "", tag_ops, schema_index)
      end)

    portal_resources = build_customer_portal_resources(portal_ops, schema_index)

    regular_resources ++ portal_resources
  end

  defp build_tag_resource(tag, package, tag_ops, schema_index) do
    class_name = tag |> String.replace("-", "_") |> Macro.camelize()

    %{
      class_name: class_name,
      package: package,
      title: Macro.camelize(tag),
      description: "#{class_name} API operations.",
      operations: Enum.map(tag_ops, &build_operation(&1, class_name, package, schema_index))
    }
  end

  defp build_customer_portal_resources(portal_ops, schema_index) do
    portal_ops
    |> Enum.group_by(&customer_portal_sub_group/1)
    |> Enum.map(fn {sub_group, ops} ->
      build_tag_resource(sub_group, "CustomerPortal", ops, schema_index)
    end)
  end

  defp customer_portal_sub_group(%{path: path}) do
    case String.split(path, "/") do
      ["", "v1", "customer-portal", segment | _] -> segment
      _ -> "general"
    end
  end

  defp build_operation(op, class_name, package, schema_index) do
    # Convert method summary to method name: "List Organizations" -> "list_organizations"
    method_name =
      (op.summary || "default") |> String.downcase() |> String.replace(~r/[^a-z0-9_]/, "_")

    content_type = request_content_type(op.spec)

    %{
      method_name: method_name,
      http_method: op.method,
      path: op.path,
      path_params: extract_path_params(op.path),
      service_class: class_name,
      service_package: package,
      encoding: if(content_type == @form, do: :form),
      # A form body on an operation with no security scheme is an OAuth client
      # credentials request (token, revoke, introspect): the credentials are in
      # the body and a Bearer header makes the server reject it.
      auth: not (content_type == @form and op.spec["security"] in [nil, []]),
      response: response_shape(op.spec, schema_index)
    }
  end

  @doc """
  The media type of an operation's request body: JSON unless the operation only
  accepts a form. `nil` when there is no body.
  """
  @spec request_content_type(map()) :: String.t() | nil
  def request_content_type(op_spec) do
    case get_in(op_spec, ["requestBody", "content"]) do
      nil -> nil
      %{@json => _} -> @json
      %{@form => _} -> @form
      other -> raise ArgumentError, "unsupported request content: #{inspect(Map.keys(other))}"
    end
  end

  # -- Response Shape ---------------------------------------------------------

  @doc """
  Classify the JSON body of an operation's first declared success response.
  """
  @spec response_shape(map(), map()) :: response_shape()
  def response_shape(op_spec, schema_index) do
    responses = op_spec["responses"] || %{}
    response = Enum.find_value(["200", "201", "202", "204"], &responses[&1])

    shape(get_in(response || %{}, ["content", @json, "schema"]), schema_index)
  end

  defp shape(%{"$ref" => ref}, schema_index) do
    name = ref_to_name(ref)

    case list_item_name(Map.get(schema_index, name)) do
      nil -> {:schema, name}
      item -> {:list, item}
    end
  end

  defp shape(%{"type" => "array", "items" => %{"$ref" => ref}}, _schema_index),
    do: {:array, ref_to_name(ref)}

  defp shape(%{"oneOf" => variants} = schema, schema_index),
    do: union_shape(variants, schema["discriminator"], schema_index)

  defp shape(%{"anyOf" => variants} = schema, schema_index),
    do: union_shape(variants, schema["discriminator"], schema_index)

  defp shape(_schema, _schema_index), do: nil

  # Paginated list wrappers have both "items" and "pagination". Domain objects
  # such as Order also have "items" (line items) but no "pagination".
  defp list_item_name(%{
         "properties" => %{"items" => %{"items" => %{"$ref" => ref}}, "pagination" => _}
       }),
       do: ref_to_name(ref)

  defp list_item_name(_schema), do: nil

  # Inline union responses. Only unions of component schemas can be typed.
  defp union_shape(variants, discriminator, schema_index) do
    variants = variants -- [%{"type" => "null"}]

    if variants != [] and Enum.all?(variants, &match?(%{"$ref" => _}, &1)) do
      variants
      |> Enum.map(&shape(&1, schema_index))
      |> Enum.uniq()
      |> common_shape(discriminator, variants, schema_index)
    end
  end

  # Every variant deserializes the same way (e.g. two list wrappers of one item).
  defp common_shape([single], _discriminator, _variants, _schema_index), do: single

  defp common_shape(_shapes, %{"propertyName" => property, "mapping" => mapping}, _, _) do
    {:discriminated, property, Map.new(mapping, fn {value, ref} -> {value, ref_to_name(ref)} end)}
  end

  defp common_shape(shapes, _discriminator, variants, schema_index) do
    names = Enum.map(variants, &ref_to_name(&1["$ref"]))

    widest_variant(names, schema_index) ||
      if Enum.all?(shapes, &match?({:schema, _}, &1)), do: {:variants, names}
  end

  # Without a discriminator, a variant whose properties include every other
  # variant's (with identical definitions) represents all of them losslessly.
  # Otherwise the deserializer picks the variant that has the response's fields.
  defp widest_variant(names, schema_index) do
    variants = Enum.map(names, &{&1, get_in(schema_index, [&1, "properties"])})

    Enum.find_value(variants, fn {name, widest} ->
      widest &&
        Enum.all?(variants, fn {_, other} -> other && Map.merge(widest, other) == widest end) &&
        {:schema, name}
    end)
  end

  # -- Schema Index -----------------------------------------------------------

  defp build_schema_index(schemas) do
    schemas
    |> Enum.filter(fn {_k, v} -> is_map(v) end)
    |> Map.new()
  end

  defp extract_path_params(path) do
    ~r/\{(\w+)\}/
    |> Regex.scan(path)
    |> Enum.map(fn [_, param] -> param end)
  end

  # -- Path Spec Parsing (for params generation) ------------------------------

  defp parse_paths(paths) do
    paths
    |> Enum.flat_map(fn {path, methods} ->
      methods
      |> Enum.filter(fn {method, _} -> Map.has_key?(@http_methods, method) end)
      |> Enum.map(fn {method, spec} ->
        key = "#{String.upcase(method)} #{path}"
        params_schema = extract_params_schema(method, spec)
        query_params = extract_query_params(spec)

        {key,
         %{
           params_schema: params_schema,
           query_params: query_params,
           path: path,
           method: method,
           summary: spec["summary"],
           description: spec["description"],
           deprecated: spec["deprecated"] == true,
           responses: spec["responses"] || %{}
         }}
      end)
    end)
    |> Map.new()
  end

  defp extract_params_schema(method, spec) when method in ["post", "put", "patch"] do
    with content_type when is_binary(content_type) <- request_content_type(spec) do
      get_in(spec, ["requestBody", "content", content_type, "schema"])
    end
  end

  defp extract_params_schema(_method, _spec), do: nil

  defp extract_query_params(spec) do
    (spec["parameters"] || [])
    |> Enum.filter(fn p -> p["in"] == "query" end)
  end

  # -- Event Type Parsing -----------------------------------------------------

  defp parse_event_types(raw, webhook_data_schemas) do
    parse_event_types_from_webhooks(raw, webhook_data_schemas)
  end

  defp parse_event_types_from_webhooks(raw, webhook_data_schemas) do
    webhooks = raw["webhooks"] || %{}
    schema_index = build_schema_index(raw["components"]["schemas"] || %{})

    webhooks
    |> Enum.flat_map(fn {webhook_key, methods} ->
      Enum.flat_map(
        methods,
        &extract_event_from_method(&1, webhook_key, schema_index, webhook_data_schemas)
      )
    end)
    |> Map.new()
  end

  defp extract_event_from_method({_method, spec}, webhook_key, schema_index, webhook_data_schemas) do
    body_schema =
      get_in(spec, ["requestBody", "content", "application/json", "schema"])

    case body_schema do
      %{"$ref" => ref} ->
        schema_name = ref_to_name(ref)
        schema = Map.get(schema_index, schema_name, %{})
        data_schema_name = Map.get(webhook_data_schemas, webhook_key)

        [
          {webhook_key,
           %{
             data_ref: data_schema_name,
             kind: "webhook",
             description: schema["description"],
             data_schema: nil,
             has_related_object: false,
             schema_fields: [:type, :data, :timestamp]
           }}
        ]

      _ ->
        []
    end
  end

  defp parse_webhook_data_schemas(raw) do
    webhooks = raw["webhooks"] || %{}
    schema_index = build_schema_index(raw["components"]["schemas"] || %{})

    webhooks
    |> Enum.flat_map(&process_webhook_schemas(&1, schema_index))
    |> Map.new()
  end

  defp process_webhook_schemas({webhook_key, methods}, schema_index) do
    Enum.flat_map(methods, fn {_method, spec} ->
      body_schema =
        get_in(spec, ["requestBody", "content", "application/json", "schema"])

      case body_schema do
        %{"$ref" => ref} ->
          wrapper_name = ref_to_name(ref)
          wrapper = Map.get(schema_index, wrapper_name, %{})

          resolve_webhook_data_ref(wrapper, webhook_key)

        _ ->
          []
      end
    end)
  end

  defp resolve_webhook_data_ref(wrapper, webhook_key) do
    # Extract data schema ref from the wrapper's data property
    data_ref = get_in(wrapper, ["properties", "data", "$ref"])

    if data_ref do
      [{webhook_key, ref_to_name(data_ref)}]
    else
      # Check anyOf on the data property
      data_any_of = get_in(wrapper, ["properties", "data", "anyOf"]) || []

      ref_variant =
        Enum.find_value(data_any_of, fn
          %{"$ref" => r} -> ref_to_name(r)
          _ -> nil
        end)

      if ref_variant do
        [{webhook_key, ref_variant}]
      else
        []
      end
    end
  end

  # -- Helpers ----------------------------------------------------------------

  defp ref_to_name("#/components/schemas/" <> name), do: name
  defp ref_to_name(ref), do: ref
end
