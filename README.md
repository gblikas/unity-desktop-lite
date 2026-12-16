# unity-desktop-lite

Unity Desktop Lite extends the ["desktop-lite"](https://github.com/devcontainers/features/tree/main/src/desktop-lite) project by the GitHub Devcontainer team, providing a lightweight desktop environment for containerized applications, particularly those involving Unity projects.

This tool facilitates a devcontainer/[codespace](https://github.com/features/codespaces) setup to manage code check-outs for Unity projects more efficiently. It allows users to monitor prefab changes, scene updates, and asset modifications directly in a codespace, bypassing the need for local cloning and potentially reducing PR approval times.

![unity-desktop-lite-demo](./unity-desktop-lite-demo.gif)


## Installation
> Please note, the prebuilt image for this repo is private ([#3](https://github.com/gblikas/unity-desktop-lite/issues/3)). Follow the steps below to build your own image (Ubuntu 22.04, Unity 2022.3.11f1 and Android Build Support). You'll need a Unity Pro, Enterprise or Industry seat to activate the Editor from the command line.
>
> **Known issues**
> - License activation at start-up has not been tested with a real Unity seat or inside a real codespace. If it fails for you, please open an issue (leave account details out of any log you attach).
> - Deleting a codespace does not return its Unity license activation. Run `unity-license return` first, or remove old activations at [id.unity.com](https://id.unity.com) (My Account > My Seats).
> - Codespaces has no GPU, so the Editor renders in software. Unity does not officially support running the Editor in a container.

1. Copy the [`unity-2022`](./unity-2022) folder to the root of your Unity project. If you don't already have a dev container, copy [`.devcontainer`](./.devcontainer) alongside it. Keep the [license](./LICENSE) and copyright notices.
2. In your copy of [`.devcontainer/devcontainer.json`](./.devcontainer/devcontainer.json) from this repo, replace the `image` line with the following. Leave `features` and the other settings in place.

   ```jsonc
   "build": {
       "dockerfile": "../unity-2022/2022.3.11f1/.devcontainer/Dockerfile",
       "context": "../unity-2022/2022.3.11f1/.devcontainer"
   },
   "overrideCommand": false,
   ```

   If you already have a dev container, merge the settings and [local features](./.devcontainer/local-features) into yours. If you're using your own Dockerfile, keep your existing `build` section. Add the desktop and Unity setup from [our Dockerfile](./unity-2022/2022.3.11f1/.devcontainer/Dockerfile) to yours and include the scripts it copies in your build context.

   The [installer](./unity-2022/2022.3.11f1/.devcontainer/unity-install.sh) downloads the Editor directly from Unity and answers `yes` to the installation prompts. Please review [Unity's terms](https://unity.com/legal/editor-terms-of-service/software) before building. Keep your image private.

3. If you're using Codespaces, commit and push your changes to your repo. Configure the following [user-level Codespaces secrets](https://github.com/settings/codespaces) and give them access to your repo.
   - `UNITY_USERNAME` (your Unity ID email address)
   - `UNITY_PASSWORD`
   - `UNITY_SERIAL` (leave unset for named-user seats)
   - `VNC_PASSWORD` (optional, defaults to `vscode`)

   Create a codespace from the branch with your changes. The license is activated when the codespace starts, so these values are never part of the image or its build log.

If you're using VS Code locally, follow steps 1 and 2, start Docker and open your project in VS Code. Run **Dev Containers: Reopen in Container** and [activate the license by hand](#local-activation) before launching Unity.

## Usage

The current implementation is intended for project managers and coders that want to check their Unity scenes, prefabs, and other objects. 

Open port `6080` in your browser from the **Ports** tab in VS Code. Connect to the noVNC desktop using your VNC password (defaults to `vscode`). Keep ports `6080` and `5901` private.

To launch Unity, run the following from the root of your Unity project in the VS Code terminal.

```bash
/opt/unity/Editor/Unity -projectPath "$PWD"
```

The license is activated automatically when the codespace starts. To manage it yourself, run these in a VS Code terminal (terminals opened inside the noVNC desktop don't receive Codespaces secrets):

```bash
unity-license status            # is a license file present?
unity-license activate          # activate from the UNITY_* secrets, unless a license file is present
unity-license activate --force  # activate again, e.g. when the Editor rejects the license it has; a failed attempt keeps the old one
unity-license return            # free the seat, e.g. before deleting the codespace
```

### Local activation

Outside Codespaces, set your credentials in the VS Code terminal inside the container and activate by hand.

```bash
export UNITY_USERNAME='you@example.com'
read -rs UNITY_PASSWORD && export UNITY_PASSWORD   # type the password; it is not shown
# export UNITY_SERIAL='your serial key'            # only if you have one
unity-license activate
```

### Review a pull request in Codespaces

On a trusted pull request, choose **Code → Codespaces** to create a codespace for the branch. Follow the [steps above](#usage) to open the desktop and launch Unity.

To add a **Review in Unity** badge to pull requests, copy [the example](./examples/review-in-unity.yml) to `.github/workflows/review-in-unity.yml` in your Unity project. If you already have the standalone workflow, replace it with this file.

The example calls our [reusable workflow](./.github/workflows/review-in-unity.yml) at `@v1`. It uses your project's built-in `GITHUB_TOKEN` with `pull-requests: write` to edit pull requests from the same repo. To pin a specific version, replace `v1` with a full commit SHA.

- Put `<!-- unity-review -->` on its own line in your pull request template where you want the badge. By default the workflow only adds a badge to new pull requests with exactly one marker.
- To add the badge without a marker, set `placement` under `with` to `prepend` or `append`.
- To show the project credit and **Add it to your repo →** link below the badge, set `show_attribution` to `true`.

The badge lets you [create or resume a codespace](https://docs.github.com/en/codespaces/setting-up-your-project-for-codespaces/setting-up-your-repository/facilitating-quick-creation-and-resumption-of-codespaces) for the branch. If you resume one, check that you're on the latest commit before reviewing.

Once the workflow is on your default branch, choose **Actions → Review in Unity → Run workflow** and enter an open pull request number. Leave **Update the description** unchecked to preview the badge in the run summary.

Check **Update the description** to insert the badge or refresh an existing workflow link after changing the attribution setting. The workflow skips the edit if it detects a change to the description. To retry, run it again after the author finishes editing. GitHub can still accept another edit between the final check and the update.

## Troubleshooting & FAQ

Unity license activation fails; not enough licenses. 
- Ensure your Unity ID has available licenses. If required, deactivate an existing license and retry. Run `unity-license return` before deleting a codespace, and remove stale activations at [id.unity.com](https://id.unity.com) (My Account > My Seats). If an activation or a return fails, Unity's log is kept in `~/.cache/unity-license/`.
- `unity-license status` only says whether a license file is present. If the Editor still reports no valid license, for example after you removed the activation at id.unity.com, run `unity-license activate --force`.
- Unity cannot read a password that starts with `-` from its command line; `unity-license` warns when it sees one.

The codespace says the Unity license was not activated because `UNITY_USERNAME` or `UNITY_PASSWORD` is not set.
- Check that the secrets exist in your [Codespaces settings](https://github.com/settings/codespaces) and that your repository is in their repository access list, then restart the codespace. Secrets are read when it starts. GitHub passes your secrets only to codespaces of repositories you can write to, and not to a codespace created from a fork's pull request. Outside Codespaces, see [Local activation](#local-activation).

Unity license activation fails; Unity personal account.
- This tool activates the license from the command line (`-serial`, `-username`, `-password`), which Unity supports for paid plans (Unity Pro, Enterprise or Industry). Unity Plus has been retired, and Unity Personal can only be activated through Unity Hub.

Launching the codespace takes a long time.
- Downloading and installing Unity takes a while. The image took about 16 minutes to build in this repo's CI, and the log can be quiet for several minutes while Unity installs. If you're building locally, Docker can reuse cached layers.
- If your Unity agreement allows it, you can [set up Codespaces prebuilds](https://docs.github.com/en/codespaces/prebuilding-your-codespaces/configuring-prebuilds) in a private repo so each new codespace doesn't have to install Unity again. A prebuild includes the Editor, so limit access to authorized users. Don't enable prebuilds on a public repo, including a fork of this one.
- License activation happens when the codespace starts, so it is not part of a prebuild. Never put Unity credentials in repository or organization Codespaces secrets.

What does `unity-desktop-lite` do with my `UNITY_USERNAME` and `UNITY_PASSWORD`?
- When the codespace starts, `unity-license` reads them from the codespace's environment (where Codespaces puts your secrets) and passes them to the Unity command line to activate the license; `unity-license return` uses them to return it. They are not written to the image, the build log or the repository. If an activation or a return fails, Unity's own log is kept in `~/.cache/unity-license/`, readable only by you. Delete it when done: it can contain your Unity ID and most of your serial key. After a success it is removed.

Does `unity-desktop-lite` work with Unity Personal accounts? 
- No. Unity documents Unity Hub as the only way to activate a Personal license, so this setup requires Unity Pro, Enterprise or Industry.

I share a repo with multiple developers. What does this mean for my Unity License and ToS? 
- Each developer needs their own Unity seat. Your license is activated in your codespace under your account, so don't share your desktop or credentials. Please check [Unity's terms](https://unity.com/legal/editor-terms-of-service/software) for restrictions on copies and remote use. Nothing here is legal advice.

## Contributing 

Contributions are welcome and greatly appreciated. To contribute, please submit a pull request with your changes for review. For areas requiring immediate attention, refer to our [issues page](https://github.com/gblikas/unity-desktop-lite/issues).
