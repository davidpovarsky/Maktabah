# Preserve the approved catalog text

The current800-key catalog has exactly the same parsed JSON before and after this change. Relative to the last approved catalog blob e504d083d7f54b03f253592e83ad42d0cea07079, the actual intended change is129 new keys and Hebrew localizations added to three existing Arabic-source keys. No existing key or translation is removed.

The reconstruction inserts those exact additions into the approved text, preserving668 unchanged entry values byte for byte and preserving all existing localizations on the three expanded keys. The approved-to-current textual diff is reduced from5927 added/3912 removed lines to2015 added/zero removed lines. The final catalog remains800 keys with identical values and top-level metadata.

This is an ordering/text-preservation change only. No Swift source, translation value or runtime behavior is changed. Historical byte-exact catalog compilation receipts remain scoped to their original bytes; they are not relabeled as a compilation of this final ordered file. The final app build must compile the actual current catalog.
