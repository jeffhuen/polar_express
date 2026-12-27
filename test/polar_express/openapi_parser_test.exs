defmodule PolarExpress.Generator.OpenAPIParserTest do
  use ExUnit.Case, async: true

  alias PolarExpress.Generator.OpenAPI

  defp ref(name), do: %{"$ref" => "#/components/schemas/" <> name}

  defp response(schema),
    do: %{
      "responses" => %{"200" => %{"content" => %{"application/json" => %{"schema" => schema}}}}
    }

  defp object(properties),
    do: %{"type" => "object", "properties" => Map.new(properties, &{&1, %{"type" => "string"}})}

  setup do
    %{
      schemas: %{
        "Narrow" => object(["id"]),
        "Wide" => object(["id", "email"]),
        "Other" => object(["slug"])
      }
    }
  end

  describe "response_shape/2 for inline unions" do
    test "keeps every branch of a discriminated union", %{schemas: schemas} do
      schema = %{
        "oneOf" => [ref("Narrow"), ref("Other")],
        "discriminator" => %{
          "propertyName" => "kind",
          "mapping" => %{
            "a" => "#/components/schemas/Narrow",
            "b" => "#/components/schemas/Other"
          }
        }
      }

      assert OpenAPI.response_shape(response(schema), schemas) ==
               {:discriminated, "kind", %{"a" => "Narrow", "b" => "Other"}}
    end

    test "without a discriminator, picks a variant that covers the others or keeps all", %{
      schemas: schemas
    } do
      covering = %{"anyOf" => [ref("Narrow"), ref("Wide")]}
      disjoint = %{"anyOf" => [ref("Wide"), ref("Other")]}

      assert OpenAPI.response_shape(response(covering), schemas) == {:schema, "Wide"}
      assert OpenAPI.response_shape(response(disjoint), schemas) == {:variants, ["Wide", "Other"]}
    end

    test "treats two list wrappers of the same item as one list" do
      wrapper = %{
        "properties" => %{"items" => %{"items" => ref("Item")}, "pagination" => %{}}
      }

      schemas = %{"Pages" => wrapper, "Cursors" => wrapper, "Item" => object(["id"])}
      schema = %{"anyOf" => [ref("Pages"), ref("Cursors")]}

      assert OpenAPI.response_shape(response(schema), schemas) == {:list, "Item"}
    end
  end

  describe "operation request metadata" do
    @describetag :tmp_dir

    test "form bodies are form encoded, and unsecured ones are sent without auth", %{
      tmp_dir: tmp_dir
    } do
      body = fn type -> %{"content" => %{type => %{"schema" => object(["a"])}}} end

      operation = fn summary, type, security ->
        %{
          "post" => %{
            "tags" => ["things"],
            "summary" => summary,
            "requestBody" => body.(type),
            "security" => security
          }
        }
      end

      form = "application/x-www-form-urlencoded"

      spec = %{
        "info" => %{"version" => "1"},
        "components" => %{"schemas" => %{}},
        "paths" => %{
          "/a" => operation.("secured form", form, [%{"pat" => []}]),
          "/b" => operation.("open form", form, nil),
          "/c" => operation.("open json", "application/json", nil)
        }
      }

      path = Path.join(tmp_dir, "spec.json")
      File.write!(path, JSON.encode!(spec))

      [resource] = OpenAPI.parse(path).resources

      assert Map.new(resource.operations, &{&1.method_name, {&1.encoding, &1.auth}}) == %{
               "secured_form" => {:form, true},
               "open_form" => {:form, false},
               "open_json" => {nil, true}
             }
    end
  end
end
