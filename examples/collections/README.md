# Prepared collections

These ZIPs are for trying import in the Shiny app. They are not part of the reference corpus, and they are not copied into the deployment directory.

- `grouped-demo.zip` has several ready analyses from the local pipeline, group labels, and one file that fails to parse. Saved MT3 and Onsets and Frames rows, when present, are cached versions of one MAESTRO Bach excerpt and keep that dataset's attribution. They are not a new transcription.
- `ungrouped-demo.zip` is the same set with the group labels omitted. The app shows those pieces as Ungrouped.
- `invalid-import.zip` is not a demo collection. Its item paths leave the archive, so import should report those items as failed and should not replace a collection already on screen.

Import the grouped or ungrouped ZIP from the data-source control. Leave `invalid-import.zip` for the error check.
