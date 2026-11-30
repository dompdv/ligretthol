defmodule LigrettholWeb.Hologram.MainLayout do
  @moduledoc """
  Hologram layout shared by all Hologram pages.

  Mirrors the Phoenix root layout: Tailwind stylesheet, same dark background.
  """

  use Hologram.Component

  def template do
    ~HOLO"""
    <!DOCTYPE html>
    <html lang="fr" class="[scrollbar-gutter:stable]">
      <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width, initial-scale=1" />
        <title>Ligrett-Hol</title>
        <link rel="stylesheet" href="/assets/app.css" />
        <Hologram.UI.Runtime />
      </head>
      <body class="bg-gray-900 antialiased">
        <slot />
      </body>
    </html>
    """
  end
end
