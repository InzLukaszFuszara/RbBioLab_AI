# frozen_string_literal: true

# SPDX-License-Identifier: GPL-3.0-or-later

module RbBioLab
  module Parameters
    # The entry a dropdown carries where leaving the field alone means "not
    # stated" rather than any of the values the field offers.
    #
    # A window has to show something in a dropdown, and the first value of a
    # list is not an answer: until v3.1.0 an untouched optional dropdown
    # quietly sent its first entry, so the application answered a question the
    # user had not been asked. Where a command treats a missing value as a
    # fact about the experiment — the zygosity nobody typed, the donor nobody
    # reported, the kind of study the design decides — the field offers this
    # entry instead, and Parameters.convert turns it back into +nil+.
    #
    # It is declared here, before the parameter groups are loaded, because the
    # groups themselves name it in their choices.
    NOT_STATED = "not stated"
  end
end
