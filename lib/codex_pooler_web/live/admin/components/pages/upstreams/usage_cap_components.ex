defmodule CodexPoolerWeb.Admin.UpstreamPageComponents.UsageCapComponents do
  @moduledoc false

  use CodexPoolerWeb, :html

  attr :form, Phoenix.HTML.Form, required: true
  attr :change_event, :string, default: "validate_usage_cap_policy"
  attr :submit_event, :string, default: "save_usage_cap_policy"
  attr :disabled, :boolean, default: false

  @spec usage_cap_policy_form(map()) :: Phoenix.LiveView.Rendered.t()
  def usage_cap_policy_form(assigns) do
    assigns =
      assigns
      |> assign(:cap_help, gettext("Routing stops giving this account new work once its weekly window, or its 30-day window on plans without a weekly one, reaches this share used, in every Pool using this upstream, so the rest stays available to the account owner. A turn already running finishes; the next turn moves to another account. The cap is approximate: requests already in flight, the rest of a running turn and requests that need a file stored on this account can take it past the cap. Leave blank for no cap."))
      |> assign(:five_hour_help, gettext("Stops new work on this account once its five-hour quota reaches this share used. Leave blank for no five-hour cap."))
      |> assign(:redemption_help, gettext("For automatic saved-reset redemption a capped account counts as paused: it never holds other accounts' banked resets back, and Pool traffic never spends its own."))

    ~H"""
    <.form
      id="usage-cap-policy-form"
      for={@form}
      phx-change={@change_event}
      phx-submit={@submit_event}
      autocomplete="off"
      class="grid gap-4"
    >
      <.cap_input
        id="usage-cap-percent"
        description_id="usage-cap-policy-help"
        errors_id="usage-cap-policy-errors"
        label={gettext("Usage cap (% of the weekly or 30-day quota)")}
        help={@cap_help}
        field={@form[:usage_cap_percent]}
        disabled={@disabled}
      />
      <.cap_input
        id="usage-cap-5h-percent"
        description_id="usage-cap-5h-policy-help"
        errors_id="usage-cap-5h-policy-errors"
        label={gettext("Usage cap (% of the five-hour quota)")}
        help={@five_hour_help}
        field={@form[:usage_cap_5h_percent]}
        disabled={@disabled}
      />
      <p id="usage-cap-policy-redemption-help" class="text-xs leading-5 text-base-content/60">{@redemption_help}</p>
    </.form>
    """
  end

  attr :id, :string, required: true
  attr :description_id, :string, required: true
  attr :errors_id, :string, required: true
  attr :label, :string, required: true
  attr :help, :string, required: true
  attr :field, Phoenix.HTML.FormField, required: true
  attr :disabled, :boolean, required: true

  defp cap_input(assigns) do
    errors =
      if assigns.field.form.action == :submit or Phoenix.Component.used_input?(assigns.field),
        do: Enum.map(assigns.field.errors, &translate_error/1),
        else: []

    assigns = assign(assigns, :errors, errors)

    ~H"""
    <div class="grid gap-2">
      <label for={@id} class="text-sm font-semibold text-base-content">{@label}</label>
      <input
        id={@id}
        type="number"
        name={@field.name}
        value={@field.value}
        min="1"
        max="99"
        step="1"
        inputmode="numeric"
        placeholder={gettext("No cap")}
        disabled={@disabled}
        class="input input-bordered w-full"
        aria-describedby={Enum.join([@description_id, "usage-cap-policy-redemption-help" | if(@errors == [], do: [], else: [@errors_id])], " ")}
        aria-invalid={if @errors != [], do: "true", else: nil}
      />
      <p id={@description_id} class="text-xs leading-5 text-base-content/60">{@help}</p>
      <div :if={@errors != []} id={@errors_id} role="alert" class="grid gap-1 text-sm text-error">
        <p :for={error <- @errors}>{error}</p>
      </div>
    </div>
    """
  end
end
