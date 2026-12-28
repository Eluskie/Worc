# Releasing Worc

The [CurseForge workflow](https://github.com/Eluskie/Worc/actions/workflows/curseforge.yml) uploads to [Worc on CurseForge](https://authors.curseforge.com/#/projects/1912313/files) when you push a new version tag on a commit already in `main`. Branch pushes and manual runs never upload.

## One-time setup

Create a [CurseForge author token](https://authors.curseforge.com/#/settings/api-tokens) and save it as the [repository Actions secret](https://github.com/Eluskie/Worc/settings/secrets/actions/new) `CF_API_TOKEN`. Keep the token out of Git and chat. The preview checks whether the secret exists. Only a tagged upload uses the token.

## Preview

In Actions, select **CurseForge release**, then **Run workflow** on **main**. Check the run summary for the files and release notes. The preview keeps the version from the source manifest.

## Publish an update

Commit the changes under `Wurk/` and push them to `main`. Write commit subjects for players. They become the release notes. Run the add-on tests in the README and test the changes in WoW.

Once the update is ready, run these commands on the commit you want to release. Replace `v1.3.1` with the next version.

```sh
git tag -a v1.3.1 -m "Release 1.3.1"
git push origin refs/tags/v1.3.1
```

The workflow packages only committed files in `Wurk/`. It writes the tag version into the ZIP's `Wurk/Wurk.toc`, leaving the source unchanged. The first release compares against 1.3.0 at `a204a01`. Later releases compare against the highest earlier version tag on this history. A tag must increase the version and include add-on changes. Interface 16001 targets Forever 1.60.1. Update the version mapping and tests when the game interface changes.

Check the upload step for the CurseForge file ID. If an upload times out, check the CurseForge files page before retrying to avoid duplicate uploads. If the run failed before uploading, fix the configuration and rerun the original tag job. CurseForge handles moderation after upload.
