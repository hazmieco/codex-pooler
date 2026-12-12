defmodule CodexPooler.Upstreams.Quota.Windows.UsageCap do
  @moduledoc """
  Reads whether an account has reached its operator usage cap.

  An operator can keep part of an account's quota for its owner by setting
  `usage_cap_percent` (1 to 99). The cap is judged on the account's long
  window: its weekly window, or, on a plan that reports no weekly window, its
  30-day window. These are the same two windows saved-reset recovery treats as
  the account's long window (`WindowClassifier.saved_reset_window?/1`). The
  separate `usage_cap_5h_percent` applies to the account's 5-hour window.
  Either cap holds the account while the corresponding reading is at or above
  the cap and its reset is still ahead. If both hold, the later reset wins.

  Freshness is not required: inside one cycle the provider's usage only rises,
  so a stale reading at or above the cap stays true until that window resets,
  and a saved reset that starts a new cycle replaces the window the same way
  `ResetRecoverySelection` does for routing.

  A cap whose window cannot be read is `:unmeasurable`: it has no effect until
  the provider reports a percentage and a future reset. A missing reading for
  one cap does not prevent the other from applying. A cap only holds back
  capacity the provider has shown; quota eligibility handles unknown evidence.

  This never changes what "exhausted" means: route filtering applies it as its
  own first step (`CodexPooler.Gateway.Routing.CandidateEligibility.UsageCap`).
  """

  alias CodexPooler.Upstreams.Quota.AccountQuotaWindow
  alias CodexPooler.Upstreams.Quota.RoutingQuotaSnapshot
  alias CodexPooler.Upstreams.Quota.Windows.ResetRecoverySelection
  alias CodexPooler.Upstreams.Quota.Windows.Routing
  alias CodexPooler.Upstreams.Quota.WindowSelector

  @type long_window_kind :: :weekly | :monthly
  @type window_kind :: long_window_kind() | :primary_5h
  @type cap_window :: :long | :five_hour
  @type t :: %{
          cap_percent: 1..99,
          used_percent: Decimal.t(),
          reset_at: DateTime.t(),
          window_kind: window_kind(),
          window: AccountQuotaWindow.t()
        }
  @type state :: :none | :unmeasurable | {:below, window_kind()} | {:reached, window_kind()}

  @doc """
  The cap in force for the snapshot's identity, or `nil` when the account is
  below its caps, has no caps, or has no corresponding quota reading.
  """
  @spec active(RoutingQuotaSnapshot.t() | nil) :: t() | nil
  def active(snapshot), do: snapshot |> evaluations() |> latest_reached()

  @doc """
  The account's cap state for display. A reached cap takes precedence over a
  missing reading for the other window.
  """
  @spec state(RoutingQuotaSnapshot.t() | nil) :: state()
  def state(snapshot) do
    states = evaluations(snapshot)

    case latest_reached(states) do
      nil -> inactive_state(states)
      cap -> {:reached, cap.window_kind}
    end
  end

  @doc "The cap state for one window, independently of the other cap."
  @spec state(RoutingQuotaSnapshot.t(), cap_window()) :: state()
  def state(snapshot, cap_window) do
    case evaluate(snapshot, cap_window) do
      {:reached, cap} -> {:reached, cap.window_kind}
      {:below, kind} -> {:below, kind}
      other -> other
    end
  end

  defp inactive_state(states) do
    if :unmeasurable in states, do: :unmeasurable, else: Enum.find(states, :none, &match?({:below, _}, &1))
  end

  defp evaluations(snapshot), do: [evaluate(snapshot, :long), evaluate(snapshot, :five_hour)]

  defp latest_reached(states) do
    states
    |> Enum.flat_map(fn
      {:reached, cap} -> [cap]
      _other -> []
    end)
    |> Enum.max_by(& &1.reset_at, DateTime, fn -> nil end)
  end

  @doc """
  The long window the cap is judged on, as routing selects it at the snapshot's
  instant: the weekly account window, or the 30-day one when there is no weekly
  window. `nil` when the account reports neither.
  """
  @spec long_window(RoutingQuotaSnapshot.t()) :: {long_window_kind(), AccountQuotaWindow.t()} | nil
  def long_window(%RoutingQuotaSnapshot{} = snapshot) do
    routing_windows =
      snapshot
      |> RoutingQuotaSnapshot.time_visible_raw_windows()
      |> ResetRecoverySelection.reject_recovered_prior_cycles(snapshot)
      |> Routing.selection_data_from_windows(at: snapshot.as_of, account_only: true)
      |> Map.fetch!(:routing_windows)

    case WindowSelector.best_account_window(routing_windows, :weekly_secondary, snapshot.as_of) do
      %AccountQuotaWindow{} = weekly ->
        {:weekly, weekly}

      nil ->
        case WindowSelector.best_account_window(routing_windows, :monthly_primary, snapshot.as_of) do
          %AccountQuotaWindow{} = monthly -> {:monthly, monthly}
          nil -> nil
        end
    end
  end

  defp five_hour_window(%RoutingQuotaSnapshot{} = snapshot) do
    snapshot
    |> RoutingQuotaSnapshot.effective_windows()
    |> WindowSelector.best_account_window(:primary_5h, snapshot.as_of)
    |> case do
      %AccountQuotaWindow{} = window -> {:primary_5h, window}
      nil -> nil
    end
  end

  defp evaluate(%RoutingQuotaSnapshot{usage_cap_percent: cap} = snapshot, :long) when is_integer(cap) and cap in 1..99,
    do: evaluate_window(long_window(snapshot), cap, snapshot.as_of)

  defp evaluate(%RoutingQuotaSnapshot{usage_cap_5h_percent: cap} = snapshot, :five_hour) when is_integer(cap) and cap in 1..99,
    do: evaluate_window(five_hour_window(snapshot), cap, snapshot.as_of)

  defp evaluate(_snapshot, _cap_window), do: :none

  defp evaluate_window(window_selection, cap, as_of) do
    with {kind, %AccountQuotaWindow{} = window} <- window_selection,
         %Decimal{} = used_percent <- window.used_percent,
         %DateTime{} = reset_at <- window.reset_at,
         :gt <- DateTime.compare(reset_at, as_of) do
      if Decimal.compare(used_percent, Decimal.new(cap)) == :lt,
        do: {:below, kind},
        else: {:reached, %{cap_percent: cap, used_percent: used_percent, reset_at: reset_at, window_kind: kind, window: window}}
    else
      _unreadable -> :unmeasurable
    end
  end
end
