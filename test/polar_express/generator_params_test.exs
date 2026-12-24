defmodule PolarExpress.Generator.ParamsGeneratorTest do
  use ExUnit.Case, async: true

  alias PolarExpress.Generator.OpenAPI
  alias PolarExpress.Generator.ParamsGenerator

  @ref "#/components/schemas/"

  @spec_document %{
    "openapi" => "3.1.0",
    "info" => %{"title" => "Params Test", "version" => "0.0.1"},
    "paths" => %{
      "/v1/gadgets/" => %{
        "post" => %{
          "tags" => ["gadgets"],
          "summary" => "Create Gadget",
          "requestBody" => %{
            "content" => %{
              "application/json" => %{"schema" => %{"$ref" => @ref <> "GadgetCreate"}}
            }
          },
          "responses" => %{}
        },
        "get" => %{
          "tags" => ["gadgets"],
          "summary" => "List Gadgets",
          "parameters" => [
            %{
              "name" => "owner_id",
              "in" => "query",
              "description" => "Filter by owner.\n\nRepeatable.",
              "schema" => %{
                "anyOf" => [
                  %{"type" => "string"},
                  %{"type" => "array", "items" => %{"type" => "string"}},
                  %{"type" => "null"}
                ]
              }
            },
            %{
              "name" => "sorting",
              "in" => "query",
              "schema" => %{
                "anyOf" => [
                  %{"type" => "array", "items" => %{"$ref" => @ref <> "Sort"}},
                  %{"type" => "null"}
                ]
              }
            }
          ],
          "responses" => %{}
        }
      }
    },
    "components" => %{
      "schemas" => %{
        "Sort" => %{"type" => "string", "enum" => ["name", "-name"]},
        "GadgetCreate" => %{
          "oneOf" => [%{"$ref" => @ref <> "Simple"}, %{"$ref" => @ref <> "Composed"}],
          "discriminator" => %{"propertyName" => "type"}
        },
        "Simple" => %{
          "type" => "object",
          "properties" => %{
            "type" => %{"type" => "string", "const" => "simple"},
            "name" => %{"type" => "string"},
            "size" => %{"type" => "integer"},
            "tags" => %{"type" => "array", "items" => %{"$ref" => @ref <> "Sort"}}
          },
          "required" => ["type", "name"]
        },
        "Composed" => %{
          "allOf" => [
            %{"$ref" => @ref <> "Named"},
            %{
              "type" => "object",
              "properties" => %{
                "type" => %{"type" => "string", "const" => "composed"},
                "size" => %{"anyOf" => [%{"type" => "string"}, %{"type" => "null"}]},
                "settings" => %{"$ref" => @ref <> "Settings"}
              },
              "required" => ["type"]
            }
          ]
        },
        "Named" => %{
          "type" => "object",
          "properties" => %{"name" => %{"type" => "string"}},
          "required" => ["name"]
        },
        "Settings" => %{"type" => "object", "properties" => %{"on" => %{"type" => "boolean"}}}
      }
    }
  }

  @moduletag :tmp_dir

  setup %{tmp_dir: tmp_dir} do
    path = Path.join(tmp_dir, "openapi.json")
    File.write!(path, RustyJson.encode!(@spec_document))
    %{files: path |> OpenAPI.parse() |> ParamsGenerator.generate() |> Map.new()}
  end

  test "request body fields come from every union variant", %{files: files} do
    content = files["lib/polar_express/params/gadgets_create_gadget_params.ex"]

    assert content =~ "defstruct [:name, :settings, :size, :tags, :type]"
    # Required by all variants.
    assert content =~ ~r/\bname: String\.t\(\),/
    assert content =~ ~r/\btype: String\.t\(\)\n/
    # Differing variant types are a union; objects and enum refs are concrete.
    assert content =~ "size: integer() | String.t() | nil"
    assert content =~ "settings: map() | nil"
    assert content =~ "tags: [String.t()] | nil"
  end

  test "query filters accept one value or a list", %{files: files} do
    content = files["lib/polar_express/params/gadgets_list_gadgets_params.ex"]

    assert content =~ "owner_id: String.t() | [String.t()] | nil"
    assert content =~ "sorting: String.t() | [String.t()] | nil"
  end

  test "generated modules compile without warnings", %{files: files} do
    {_modules, diagnostics} =
      Code.with_diagnostics(fn ->
        Enum.flat_map(files, fn {path, content} -> Code.compile_string(content, path) end)
      end)

    assert diagnostics == []
  end
end
