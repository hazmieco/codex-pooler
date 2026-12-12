defmodule CodexPoolerWeb.Admin.UsageCapPolicyForm do
  @moduledoc false

  use Gettext, backend: CodexPoolerWeb.Gettext

  import Phoenix.Component, only: [to_form: 2]

  alias Ecto.Changeset

  @types %{usage_cap_percent: :integer, usage_cap_5h_percent: :integer}
  @fields Map.keys(@types)
  @param_keys Enum.map(@fields, &Atom.to_string/1)
  @empty_policy %{usage_cap_percent: nil, usage_cap_5h_percent: nil}

  @type attrs :: %{optional(:usage_cap_percent) => 1..99 | nil, optional(:usage_cap_5h_percent) => 1..99 | nil}
  @type policy :: %{required(:usage_cap_percent) => 1..99 | nil, required(:usage_cap_5h_percent) => 1..99 | nil}
  @type params :: %{optional(String.t() | atom()) => term()}
  @type action :: :validate | :submit | nil

  @spec form(policy(), params(), action()) :: Phoenix.HTML.Form.t()
  def form(policy, params \\ %{}, action \\ nil)

  def form(policy, params, action) do
    changeset =
      if params == %{} and is_nil(action) do
        Changeset.change({policy, @types})
      else
        changeset(params)
      end

    changeset
    |> Map.put(:action, action)
    |> form_for_changeset()
  end

  @spec form_for_changeset(Changeset.t()) :: Phoenix.HTML.Form.t()
  def form_for_changeset(%Changeset{} = changeset) do
    to_form(changeset, as: :usage_cap_policy)
  end

  @spec changeset(term()) :: Changeset.t()
  def changeset(params) when is_map(params) and not is_struct(params) do
    {@empty_policy, @types}
    |> Changeset.cast(Map.take(params, @param_keys), @fields)
    |> Changeset.validate_number(:usage_cap_percent, greater_than_or_equal_to: 1, less_than_or_equal_to: 99)
    |> Changeset.validate_number(:usage_cap_5h_percent, greater_than_or_equal_to: 1, less_than_or_equal_to: 99)
    |> validate_param_keys(params)
  end

  def changeset(_params) do
    {@empty_policy, @types}
    |> Changeset.change()
    |> Changeset.add_error(:usage_cap_percent, dgettext("errors", "must be a policy form"))
  end

  @spec parse(term()) :: {:ok, attrs()} | {:error, Changeset.t()}
  def parse(params) do
    with {:ok, values} <- params |> changeset() |> Changeset.apply_action(:submit) do
      # An explicit blank clears the cap; omitting a field leaves it alone.
      fields = Enum.filter(@fields, &Map.has_key?(params, Atom.to_string(&1)))
      {:ok, Map.take(values, fields)}
    end
  end

  @spec validate_param_keys(Changeset.t(), params()) :: Changeset.t()
  defp validate_param_keys(changeset, params) do
    if Enum.all?(Map.keys(params), &(&1 in @param_keys)) do
      changeset
    else
      Changeset.add_error(changeset, :usage_cap_percent, dgettext("errors", "contains unexpected fields"))
    end
  end
end
