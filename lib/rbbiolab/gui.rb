# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  # The GTK4 desktop front end.
  #
  # The window is a ribbon above the work area: Gui::Ribbon declares the tabs and
  # their commands as data, and Gui::Application builds the widgets from that
  # declaration. Everything under this namespace calls the domain layer and the
  # domain layer never calls back into it (KNOWLEDGE.md §2).
  #
  # Only Gui::Application requires +gtk4+; Gui::Ribbon is plain data, so the
  # ribbon can be inspected and tested without a display server.
  module Gui
  end
end
