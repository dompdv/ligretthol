defmodule LigrettholWeb.CoreComponents do
  @moduledoc """
  Provides core UI components.
  """
  use Phoenix.Component

  alias Phoenix.LiveView.JS

  @doc """
  Renders flash notices.
  """
  attr :flash, :map, default: %{}, doc: "the map of flash messages to display"

  def flash_group(assigns) do
    ~H"""
    <div class="fixed top-2 right-2 z-50 w-80 sm:w-96 flex flex-col gap-3 items-end">
      <.flash :if={msg = Phoenix.Flash.get(@flash, :info)} kind={:info} title="Info!">
        {msg}
      </.flash>
      <.flash :if={msg = Phoenix.Flash.get(@flash, :error)} kind={:error} title="Error!">
        {msg}
      </.flash>
    </div>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.
  """
  attr :kind, :atom, values: [:info, :error], doc: "used for styling and flash lookup"
  attr :title, :string, default: nil

  slot :inner_block, required: true

  def flash(assigns) do
    assigns =
      assigns
      |> assign_new(:id, fn -> "flash-#{assigns.kind}" end)

    ~H"""
    <div
      :if={@kind == :info}
      id={@id}
      phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> hide("##{@id}")}
      role="alert"
      class="fixed top-2 right-2 z-50 mr-2 w-80 sm:w-96 px-3 py-4 md:px-4 rounded-lg bg-emerald-50 text-emerald-800 ring-1 ring-emerald-500 p-3 shadow-md shadow-zinc-900/5 ring-zinc-900/5"
    >
      <p :if={@title} class="flex items-center gap-1.5 text-sm font-semibold leading-6">
        {@title}
      </p>
      <p class="mt-2 text-sm leading-5">{render_slot(@inner_block)}</p>
    </div>

    <div
      :if={@kind == :error}
      id={@id}
      phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> hide("##{@id}")}
      role="alert"
      class="fixed top-2 right-2 z-50 mr-2 w-80 sm:w-96 px-3 py-4 md:px-4 rounded-lg bg-rose-50 text-rose-900 shadow-md ring-1 ring-rose-500 p-3 shadow-zinc-900/5 ring-zinc-900/5"
    >
      <p :if={@title} class="flex items-center gap-1.5 text-sm font-semibold leading-6">
        {@title}
      </p>
      <p class="mt-2 text-sm leading-5">{render_slot(@inner_block)}</p>
    </div>
    """
  end

  @doc """
  Renders a button.
  """
  attr :type, :string, default: nil
  attr :class, :string, default: nil
  attr :rest, :global, include: ~w(disabled form name value phx-click phx-disable-with)

  slot :inner_block, required: true

  def button(assigns) do
    ~H"""
    <button
      type={@type}
      class={[
        "phx-submit-loading:opacity-75 rounded-lg bg-zinc-900 hover:bg-zinc-700 py-2 px-3",
        "text-sm font-semibold leading-6 text-white active:text-white/80",
        @class
      ]}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  @doc """
  Renders an input with label and error messages.
  """
  attr :id, :any, default: nil
  attr :name, :any
  attr :label, :string, default: nil
  attr :value, :any
  attr :type, :string, default: "text"
  attr :placeholder, :string, default: nil

  attr :field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"

  attr :rest, :global,
    include:
      ~w(autocomplete disabled form maxlength minlength pattern placeholder readonly required size)

  def input(%{field: %Phoenix.HTML.FormField{} = field} = assigns) do
    assigns
    |> assign(field: nil, id: assigns.id || field.id)
    |> assign_new(:name, fn -> field.name end)
    |> assign_new(:value, fn -> field.value end)
    |> input()
  end

  def input(assigns) do
    ~H"""
    <div>
      <.label :if={@label} for={@id}>{@label}</.label>
      <input
        type={@type}
        name={@name}
        id={@id}
        value={@value}
        placeholder={@placeholder}
        class="mt-2 block w-full rounded-lg border-zinc-300 text-zinc-900 focus:ring-0 focus:border-zinc-400 sm:text-sm sm:leading-6"
        {@rest}
      />
    </div>
    """
  end

  @doc """
  Renders a label.
  """
  attr :for, :string, default: nil
  slot :inner_block, required: true

  def label(assigns) do
    ~H"""
    <label for={@for} class="block text-sm font-semibold leading-6 text-zinc-800">
      {render_slot(@inner_block)}
    </label>
    """
  end

  @doc """
  Renders a simple form.
  """
  attr :for, :any, required: true, doc: "the datastructure for the form"
  attr :as, :any, default: nil, doc: "the server side parameter to collect all input under"

  attr :rest, :global,
    include:
      ~w(autocomplete name rel action enctype method novalidate target multipart phx-submit phx-change)

  slot :inner_block, required: true
  slot :actions, doc: "the slot for form actions, such as a submit button"

  def simple_form(assigns) do
    ~H"""
    <.form :let={f} for={@for} as={@as} {@rest}>
      <div class="space-y-4">
        {render_slot(@inner_block, f)}
        <div :for={action <- @actions} class="flex items-center gap-4">
          {render_slot(action, f)}
        </div>
      </div>
    </.form>
    """
  end

  ## JS Commands

  def hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"transition-all transform ease-in duration-200",
         "opacity-100 translate-y-0 sm:scale-100",
         "opacity-0 translate-y-4 sm:translate-y-0 sm:scale-95"}
    )
  end
end
