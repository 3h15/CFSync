defmodule CFSync.EntryTest do
  use ExUnit.Case, async: true

  doctest CFSync.Entry

  alias CFSync.Entry

  import ExUnit.CaptureLog

  defmodule Page do
    defstruct [
      :data_arg
    ]

    def new(data) do
      %__MODULE__{
        data_arg: data
      }
    end
  end

  test "new/5 Creates a new entry with correct fields struct" do
    content_types = %{
      "content_type_id" => %{
        content_type: :content_type_key,
        fields_module: Page
      }
    }

    store = make_ref()

    data = %{
      "sys" => %{
        "id" => "ABCDEF",
        "type" => "Entry",
        "revision" => 12,
        "createdAt" => "2022-01-01T00:00:00Z",
        "updatedAt" => "2022-01-02T00:00:00Z",
        "contentType" => %{
          "sys" => %{
            "id" => "content_type_id"
          }
        },
        "space" => %{
          "sys" => %{
            "id" => "GHIJKL"
          }
        }
      },
      "fields" => %{"name" => %{"en_US" => "A name"}}
    }

    assert %Entry{
             store: ^store,
             id: "ABCDEF",
             revision: 12,
             created_at: ~U[2022-01-01 00:00:00Z],
             updated_at: ~U[2022-01-02 00:00:00Z],
             space_id: "GHIJKL",
             content_type: :content_type_key,
             locale: :en,
             fields: %Page{data_arg: data_arg}
           } = Entry.new(data, content_types, %{en: "en_US"}, store, :en)

    # Assert extractors are called with the correct data
    assert data_arg == %{
             store: store,
             fields: %{"name" => %{"en_US" => "A name"}},
             locales: %{en: "en_US"},
             locale: :en
           }
  end

  test "It logs an error when content-type mapping is missing" do
    store = make_ref()

    data = %{
      "sys" => %{
        "id" => "ABCDEF",
        "type" => "Entry",
        "revision" => 12,
        "createdAt" => "2022-01-01T00:00:00Z",
        "updatedAt" => "2022-01-01T00:00:00Z",
        "contentType" => %{
          "sys" => %{
            "id" => "unknown_content_type_id"
          }
        },
        "space" => %{
          "sys" => %{
            "id" => "GHIJKL"
          }
        }
      },
      "fields" => %{}
    }

    content_types = %{}

    {result, log} =
      with_log(
        [level: :error],
        fn ->
          Entry.new(data, content_types, %{en: "en_US"}, store, :en)
        end
      )

    assert %Entry{
             content_type: :unknown,
             fields: nil
           } = result

    assert log =~ "CFSync mapping error for content type \"unknown_content_type_id\":"
    assert log =~ "No mapping provided for this content type."
  end

  test "It logs an error when content-type has invalid mapping parameters" do
    store = make_ref()

    content_types = %{
      "content_type_id" => %{
        content_type: :content_type_key,
        fields_module: "not_a_module"
      }
    }

    data = %{
      "sys" => %{
        "id" => "ABCDEF",
        "type" => "Entry",
        "revision" => 12,
        "createdAt" => "2022-01-01T00:00:00Z",
        "updatedAt" => "2022-01-01T00:00:00Z",
        "contentType" => %{
          "sys" => %{
            "id" => "content_type_id"
          }
        },
        "space" => %{
          "sys" => %{
            "id" => "GHIJKL"
          }
        }
      },
      "fields" => %{}
    }

    {result, log} =
      with_log(
        [level: :error],
        fn ->
          Entry.new(data, content_types, %{en: "en_US"}, store, :en)
        end
      )

    assert %Entry{
             content_type: :unknown,
             fields: nil
           } = result

    assert log =~ "CFSync mapping error for content type \"content_type_id\":"
    assert log =~ "Invalid mapping."
  end

  test "It logs an error when module for content type is not defined" do
    store = make_ref()

    content_types = %{
      "content_type_id" => %{
        content_type: :content_type_key,
        fields_module: Module.That.Does.Not.Exist
      }
    }

    data = %{
      "sys" => %{
        "id" => "ABCDEF",
        "type" => "Entry",
        "revision" => 12,
        "createdAt" => "2022-01-01T00:00:00Z",
        "updatedAt" => "2022-01-01T00:00:00Z",
        "contentType" => %{
          "sys" => %{
            "id" => "content_type_id"
          }
        },
        "space" => %{
          "sys" => %{
            "id" => "GHIJKL"
          }
        }
      },
      "fields" => %{}
    }

    {result, log} =
      with_log(
        [level: :error],
        fn ->
          Entry.new(data, content_types, %{en: "en_US"}, store, :en)
        end
      )

    assert %Entry{
             content_type: :unknown,
             fields: nil
           } = result

    assert log =~ "CFSync mapping error for content type \"content_type_id\":"
    assert log =~ "Undefined fields module: Module.That.Does.Not.Exist"
  end
end
