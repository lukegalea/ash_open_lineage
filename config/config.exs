# SPDX-FileCopyrightText: 2026 Luke Galea
#
# SPDX-License-Identifier: MIT

import Config

# Recommended by Ash: counts unicode codepoints, which is how SQL data layers
# count string length, so validation is consistent everywhere.
config :ash, default_string_length_count: :codepoints

# A test changes an :ash_open_lineage setting for its own process tree with
# `ScopedEnv.Test.put_env/3`, not `Application.put_env/3`, and can then run async.
if config_env() == :test do
  config :scoped_env, process_overrides?: true
end
