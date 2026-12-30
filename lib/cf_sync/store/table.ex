defmodule CFSync.Store.Table do
  @moduledoc false

  alias CFSync.Entry
  alias CFSync.Asset
  alias CFSync.Link

  @spec new(atom) :: :ets.tid()
  def new(name) when is_atom(name) do
    :ets.new(name, [
      :named_table,
      :ordered_set,
      :protected,
      write_concurrency: false,
      read_concurrency: true
    ])

    case :ets.whereis(name) do
      # coveralls-ignore-start
      :undefined ->
        raise "Unable to create ETS table"

      # coveralls-ignore-stop

      ref ->
        ref
    end
  end

  @spec get_table_reference_for_name(atom) :: :ets.tid()
  def get_table_reference_for_name(name) do
    case :ets.whereis(name) do
      # coveralls-ignore-start
      :undefined ->
        raise "Could not find ETS table"

      # coveralls-ignore-stop

      ref ->
        ref
    end
  end

  @spec put(:ets.tid(), CFSync.Asset.t() | CFSync.Entry.t()) :: true
  def put(ref, %Entry{id: id, locale: locale, content_type: content_type} = entry) do
    key = {:entry, id, locale}

    # Drop the index row of the previous content type, if the entry had another one.
    case :ets.lookup(ref, key) do
      [{_key, old_content_type, _entry}] when old_content_type != content_type ->
        :ets.delete(ref, index_key(old_content_type, locale, id))

      _ ->
        :ok
    end

    # A list is inserted atomically: readers see the entry and its index row together.
    :ets.insert(ref, [{key, content_type, entry}, {index_key(content_type, locale, id)}])
  end

  def put(ref, %Asset{id: id, locale: locale} = asset),
    do: put(ref, :asset, id, locale, :asset, asset)

  @spec get_entry(:ets.tid(), binary(), atom()) :: nil | Entry.t()
  def get_entry(ref, entry_id, locale) do
    case :ets.lookup(ref, {:entry, entry_id, locale}) do
      [{_key, _content_type, entry}] -> entry
      _ -> nil
    end
  end

  @spec get_asset(:ets.tid(), binary(), atom()) :: nil | Asset.t()
  def get_asset(ref, asset_id, locale) do
    case :ets.lookup(ref, {:asset, asset_id, locale}) do
      [{_key, _content_type, asset}] -> asset
      _ -> nil
    end
  end

  @spec get_assets(:ets.tid(), atom()) :: list
  def get_assets(ref, locale) do
    records = :ets.match_object(ref, {{:asset, :_, locale}, :_, :_})

    for {_key, _content_type, asset} <- records do
      asset
    end
  end

  @spec get_entries(:ets.tid(), atom()) :: list
  def get_entries(ref, locale) do
    records = :ets.match_object(ref, {{:entry, :_, locale}, :_, :_})

    for {_key, _content_type, entry} <- records do
      entry
    end
  end

  @spec get_entries_for_content_type(:ets.tid(), content_type :: atom, locale :: atom) :: list
  # Assets are stored under the :asset content type and have always been returned by
  # this function. They are not indexed: read them by their key prefix.
  def get_entries_for_content_type(ref, :asset, locale), do: get_assets(ref, locale)

  def get_entries_for_content_type(ref, content_type, locale) do
    for id <- get_entry_ids_for_content_type(ref, content_type, locale),
        {_key, ^content_type, entry} <- :ets.lookup(ref, {:entry, id, locale}) do
      entry
    end
  end

  @spec get_entry_ids_for_content_type(:ets.tid(), content_type :: atom, locale :: atom) ::
          [binary]
  # Assets are not indexed: read their ids from their keys, to stay consistent with
  # get_entries_for_content_type/3.
  def get_entry_ids_for_content_type(ref, :asset, locale) do
    :ets.select(ref, [{{{:asset, :"$1", locale}, :_, :_}, [], [:"$1"]}])
  end

  def get_entry_ids_for_content_type(ref, content_type, locale) do
    # The key prefix is bound: on an ordered_set this is a range scan of the index rows
    # of this content type and locale, not a scan of the whole table.
    :ets.select(ref, [{{index_key(content_type, locale, :"$1")}, [], [:"$1"]}])
  end

  @spec get_link_target(Link.t()) :: nil | Entry.t() | Asset.t()
  def get_link_target(%Link{store: store, type: :entry, id: id, locale: locale}) do
    get_entry(store, id, locale)
  end

  def get_link_target(%Link{store: store, type: :asset, id: id, locale: locale}) do
    get_asset(store, id, locale)
  end

  @spec delete_entry(:ets.tid(), binary(), atom()) :: true
  def delete_entry(ref, entry_id, entry_locale) do
    key = {:entry, entry_id, entry_locale}

    case :ets.lookup(ref, key) do
      [{_key, content_type, _entry}] ->
        :ets.delete(ref, index_key(content_type, entry_locale, entry_id))

      _ ->
        :ok
    end

    :ets.delete(ref, key)
  end

  @spec delete_asset(:ets.tid(), binary(), atom()) :: true
  def delete_asset(ref, asset_id, asset_locale) do
    :ets.delete(ref, {:asset, asset_id, asset_locale})
  end

  # Secondary index, in the same table: one row per entry, keyed by content type first.
  # These keys are 4-tuples in 1-tuple rows, so they sort after the {type, id, locale}
  # keys and never match the patterns used to read entries and assets.
  defp index_key(content_type, locale, id), do: {:entry_of_content_type, content_type, locale, id}

  defp put(ref, type, id, locale, content_type, record) do
    key = {type, id, locale}
    :ets.insert(ref, {key, content_type, record})
  end
end
